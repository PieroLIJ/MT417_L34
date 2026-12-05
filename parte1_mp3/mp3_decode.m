function [y, info] = mp3_decode(mp3In, wavOut)
% MP3_DECODE  Decodificador MPEG-1 Layer III (mono, 44.1 kHz, sin bloques mixtos).
%   [y, info] = mp3_decode('archivo.mp3')            devuelve la senal
%   mp3_decode('archivo.mp3', 'salida.wav')          ademas escribe el .wav (16 bits)
%   info.errores: tramas con CRC incorrecto, tramas sin datos en la reserva, granulos donde
%   Huffman se paso de su longitud, y bytes saltados buscando la sincronia.
%
% Orden de la norma: sincronizacion y verificacion de errores, informacion lateral, factores
% de escala, Huffman, recuantificacion (ec. 10), reordenamiento de bloques cortos,
% reconstruccion de alias, IMDCT con solapamiento y suma, inversion de frecuencia y banco
% polifasico de sintesis.
fid  = fopen(mp3In, 'r');   assert(fid > 0, 'No se pudo abrir %s', mp3In);
data = fread(fid, inf, 'uint8=>double');   fclose(fid);
nBy  = numel(data);
cfg  = mp3_config(44100, 128);
st   = mp3_state_init(cfg);
slen1 = [0 0 0 0 3 1 1 1 2 2 2 3 3 3 4 4];
slen2 = [0 1 2 3 0 1 2 3 1 2 3 1 2 3 2 3];
grupos = [1 6; 7 11; 12 16; 17 21];

y    = zeros(1152 * ceil(nBy / 100), 1);   nY = 0;      % se recorta al final
res  = zeros(0, 1);                                     % reserva: bits de datos principales
sfAnt = zeros(21, 1);
err  = struct('crc', 0, 'reserva', 0, 'desborde', 0, 'sinc', 0);
tipos = zeros(0, 1);   tasas = zeros(0, 1);
pos  = 1;                                               % byte actual (base 1)
if nBy > 10 && isequal(data(1:3).', double('ID3'))      % salta una etiqueta ID3v2 inicial
    pos = 11 + data(7:10).' * [2097152; 16384; 128; 1];
end

while pos + 3 <= nBy
    % --- 1) Sincronizacion: 0xFFF, MPEG-1, capa III ---
    if ~(data(pos) == 255 && bitand(data(pos+1), 254) == 250)
        pos = pos + 1;   err.sinc = err.sinc + 1;   continue;
    end
    b3 = data(pos+2);   b4 = data(pos+3);
    prot  = bitand(data(pos+1), 1);                     % 1 = sin CRC
    iTasa = floor(b3 / 16);
    iFs   = bitand(floor(b3 / 4), 3);
    pad   = bitand(floor(b3 / 2), 1);
    modo  = floor(b4 / 64);
    if iTasa == 0 || iTasa == 15 || iFs ~= 0
        pos = pos + 1;   err.sinc = err.sinc + 1;   continue;
    end
    assert(modo == 3, 'Este decodificador solo admite archivos mono');
    L = floor(144000 * cfg.tasas(iTasa + 1) / 44100) + pad;      % bytes de la trama
    if pos + L - 1 > nBy, break; end
    nCab = 4 + 2*(prot == 0) + 17;                               % cabecera + CRC + informacion lateral
    hb   = a_bits(data(pos : pos + nCab - 1));

    % --- Verificacion de errores (CRC-16 opcional) ---
    q = 32;
    if prot == 0
        if crc16_mp3([hb(17:32); hb(49:184)]) ~= leer(hb, 32, 16), err.crc = err.crc + 1; end
        q = 48;
    end

    % --- 2) Informacion lateral ---
    mdb   = leer(hb, q, 9);
    scfsi = hb(q + 15 : q + 18).';
    q     = q + 18;
    gr    = struct('part2_3_length', {0, 0}, 'big_values', 0, 'global_gain', 0, 'scalefac_compress', 0, ...
                   'block_type', 0, 'mixed', 0, 'table_select', [0 0 0], 'subblock_gain', [0 0 0], ...
                   'region0_count', 0, 'region1_count', 0, 'preflag', 0, 'scalefac_scale', 0, ...
                   'count1table_select', 0);
    for g = 1:2
        gr(g).part2_3_length    = leer(hb, q, 12);
        gr(g).big_values        = leer(hb, q + 12, 9);
        gr(g).global_gain       = leer(hb, q + 21, 8);
        gr(g).scalefac_compress = leer(hb, q + 29, 4);
        wsf = hb(q + 34);   q = q + 34;
        if wsf
            gr(g).block_type    = leer(hb, q, 2);
            gr(g).mixed         = hb(q + 3);
            gr(g).table_select  = [leer(hb, q + 3, 5), leer(hb, q + 8, 5), 0];
            gr(g).subblock_gain = [leer(hb, q + 13, 3), leer(hb, q + 16, 3), leer(hb, q + 19, 3)];
        else
            gr(g).table_select  = [leer(hb, q, 5), leer(hb, q + 5, 5), leer(hb, q + 10, 5)];
            gr(g).region0_count = leer(hb, q + 15, 4);
            gr(g).region1_count = leer(hb, q + 19, 3);
        end
        q = q + 22;
        gr(g).preflag            = hb(q + 1);
        gr(g).scalefac_scale     = hb(q + 2);
        gr(g).count1table_select = hb(q + 3);
        q = q + 3;
    end

    % --- Reserva de bits: los datos de esta trama empiezan mdb bytes antes de su cabecera ---
    ini = numel(res) - 8*mdb;                                   % bit de inicio (base 0) en la reserva
    res = [res; a_bits(data(pos + nCab : pos + L - 1))];        %#ok<AGROW>
    pos = pos + L;
    tasas(end+1, 1) = cfg.tasas(iTasa + 1);                     %#ok<AGROW>
    if ini < 0                                                  % faltan datos de tramas anteriores
        err.reserva = err.reserva + 1;
        for g = 1:2
            [S, st]   = hybrid_imdct(zeros(576, 1), 0, st, cfg);
            [pcm, st] = polyphase_synthesis(S, st, cfg);
            y(nY + (1:576)) = pcm;   nY = nY + 576;   tipos(end+1, 1) = -1;   %#ok<AGROW>
        end
        continue;
    end
    nmb = numel(res) - ini;                                     % bits realmente disponibles
    mb  = [res(ini + 1 : end); zeros(64, 1)];                   % (con margen de lectura)
    mp  = 0;                                                    % puntero de bit (base 0)

    for g = 1:2
        d  = gr(g);   bt = d.block_type;
        assert(~d.mixed, 'Los bloques mixtos no estan soportados');
        fin = min(mp + d.part2_3_length, nmb);

        % --- 3) Factores de escala ---
        s1 = slen1(d.scalefac_compress + 1);   s2 = slen2(d.scalefac_compress + 1);
        if bt ~= 2
            sf = zeros(21, 1);
            for k = 1:4
                j = grupos(k, 1) : grupos(k, 2);
                if g == 2 && scfsi(k)
                    sf(j) = sfAnt(j);                           % reutiliza los del granulo 1
                else
                    for i = j
                        if i <= 11, n = s1; else, n = s2; end
                        sf(i) = leer(mb, mp, n);   mp = mp + n;
                    end
                end
            end
            sfAnt = sf;
        else
            sf = zeros(36, 1);
            for i = 1:36
                if i <= 18, n = s1; else, n = s2; end
                sf(i) = leer(mb, mp, n);   mp = mp + n;
            end
            sfAnt = zeros(21, 1);
        end

        % --- 4) Decodificacion de Huffman ---
        gh = struct('block_type', bt, 'region0_count', d.region0_count, 'region1_count', d.region1_count);
        [r1, r2] = huff_regiones(gh, cfg);
        [ix, mp, desb] = huff_leer(mb, mp, fin, nmb, d, r1, r2, cfg.huf);
        err.desborde = err.desborde + desb;
        mp = fin;                                               % lo que sobra son bits de relleno

        % --- 5) y 6) Recuantificacion y reordenamiento de bloques cortos ---
        gq = struct('block_type', bt, 'scalefac', sf, 'preflag', d.preflag, 'scalefac_scale', d.scalefac_scale, ...
                    'global_gain', d.global_gain, 'ix', abs(ix), 'sgn', ix < 0, 'subblock_gain', d.subblock_gain);
        xr = mp3_descuantizar(gq, cfg);

        % --- 7) a 10) Alias, IMDCT + solapamiento, inversion de frecuencia y sintesis ---
        xr        = alias_reconstruction(xr, bt);
        [S, st]   = hybrid_imdct(xr, bt, st, cfg);
        [pcm, st] = polyphase_synthesis(S, st, cfg);
        y(nY + (1:576)) = pcm;   nY = nY + 576;
        tipos(end+1, 1) = bt;                                   %#ok<AGROW>
    end
    if numel(res) > 65536, res = res(end - 32767 : end); end    % basta con los ultimos 4 kB
end
y    = y(1:nY);
info = struct('errores', err, 'tipos', tipos, 'tasas', tasas, 'nTramas', numel(tasas), 'fs', 44100);
if nargin > 1 && ~isempty(wavOut)
    audiowrite(wavOut, max(min(y, 1), -1), 44100, 'BitsPerSample', 16);
end
end

% -------------------------------------------------------------------------
function b = a_bits(bytes)
% Bytes -> columna de bits (MSB primero).
n = numel(bytes);
b = reshape(bitand(floor(repmat(bytes(:).', 8, 1) ./ repmat(2.^(7:-1:0).', 1, n)), 1), [], 1);
end

function v = leer(b, p, n)
% Entero de n bits que empieza en el bit p (base 0), MSB primero.
v = 0;
for k = 1:n
    v = 2*v + b(p + k);
end
end

function [ix, mp, desb] = huff_leer(mb, mp, fin, nmb, d, r1, r2, hu)
% Decodifica big_values (pares) y count1 (cuadruplas) de un granulo. ix lleva signo.
ix   = zeros(580, 1);
desb = 0;
bigv = min(2*d.big_values, 576);
i    = 0;
while i < bigv
    t = d.table_select(1 + (i >= r1) + (i >= r2));
    if i < r1, lim = min(r1, bigv); elseif i < r2, lim = min(r2, bigv); else, lim = bigv; end
    if t == 0 || isempty(hu.arbH{t+1}), i = lim; continue; end      % tabla 0: la region vale cero
    ch = hu.arbH{t+1};   sy = hu.arbS{t+1};   lb = hu.linbits(t+1);
    while i < lim                                   % todos los pares de esta region usan la tabla t
        n = 1;
        while sy(n) < 0 && mp < nmb
            n  = ch(n, mb(mp + 1) + 1);
            mp = mp + 1;
        end
        s = max(sy(n), 0);
        x = floor(s / 16);   yv = s - 16*x;
        if t > 15 && x == 15
            for k = 1:lb, x = x + mb(mp + k) * 2^(lb - k); end
            mp = mp + lb;
        end
        if x ~= 0
            if mb(mp + 1), x = -x; end
            mp = mp + 1;
        end
        if t > 15 && yv == 15
            for k = 1:lb, yv = yv + mb(mp + k) * 2^(lb - k); end
            mp = mp + lb;
        end
        if yv ~= 0
            if mb(mp + 1), yv = -yv; end
            mp = mp + 1;
        end
        ix(i + 1) = x;   ix(i + 2) = yv;
        i = i + 2;
    end
end
ch = hu.arbH{33 + d.count1table_select};   sy = hu.arbS{33 + d.count1table_select};
while mp < fin && i <= 572
    n = 1;
    while sy(n) < 0 && mp < nmb
        n  = ch(n, mb(mp + 1) + 1);
        mp = mp + 1;
    end
    s = max(sy(n), 0);
    v = [floor(s/8), bitand(floor(s/4), 1), bitand(floor(s/2), 1), bitand(s, 1)];
    for k = 1:4
        if v(k) ~= 0
            if mb(mp + 1), v(k) = -1; end
            mp = mp + 1;
        end
    end
    if mp > fin, break; end                         % la cuadrupla se paso del final: se descarta
    ix(i + (1:4)) = v;
    i = i + 4;
end
if mp > fin, desb = 1; end
ix = ix(1:576);
end
