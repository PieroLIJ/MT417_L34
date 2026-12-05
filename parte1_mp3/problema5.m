function problema5()
% PROBLEMA5  Formateo del flujo de bits y decodificador (incisos a-d).
%   Genera los .mp3 y los .wav decodificados en /datos/resultados/p5.
raiz  = fileparts(mfilename('fullpath'));
datos = fullfile(raiz, '..', 'datos');
sal   = fullfile(datos, 'resultados', 'p5');
if ~exist(sal, 'dir'), mkdir(sal); end

fs   = 44100;
tasa = 128;
dur  = 10;                                        % segundos de cada senal
nombres = {'tono', 'musica', 'transitorios'};
ret  = 1057;                                      % retardo codificador + decodificador (muestras)

%% (a) Codificacion y formato del flujo
fprintf('(a) Bytes por trama = 144*R/fs = 144*%d/%d = %.3f -> %d bytes, y %d cuando hay relleno (padding)\n', ...
        1000*tasa, fs, 144000*tasa/fs, floor(144000*tasa/fs), floor(144000*tasa/fs) + 1);
X = cell(3, 1);   INFO = cell(3, 1);
for s = 1:3
    x = senal_prueba(nombres{s}, datos, fs);
    x = x(1 : min(numel(x), dur*fs));
    X{s}  = x;
    arch  = fullfile(sal, sprintf('%s_%d.mp3', nombres{s}, tasa));
    tic;  INFO{s} = mp3_encode(x, arch, tasa);  t = toc;
    d   = dir(arch);
    nFr = numel(INFO{s}.tr);
    nb  = [INFO{s}.tr.nbytes];
    fprintf('    %-13s: %d tramas, %d bytes (esperado %d), %d tramas con relleno (%.1f %%), tasa %.3f kbit/s, %.1f s de computo\n', ...
            nombres{s}, nFr, d.bytes, sum(nb), sum(nb > min(nb)), 100*mean(nb > min(nb)), ...
            8*d.bytes / (1152*nFr/fs) / 1000, t);
end
% Cabecera de la primera trama, campo por campo
fid = fopen(fullfile(sal, sprintf('musica_%d.mp3', tasa)), 'r');  b = fread(fid, 4, 'uint8');  fclose(fid);
fprintf('    Cabecera de la primera trama: %02X %02X %02X %02X\n', b);
fprintf('      sincronia 0x%03X, ID %d (MPEG-1), capa %d (01 = III), proteccion %d (1 = sin CRC), indice de tasa %d (%d kbit/s),\n', ...
        16*b(1) + floor(b(2)/16), bitand(floor(b(2)/8), 1), bitand(floor(b(2)/2), 3), bitand(b(2), 1), floor(b(3)/16), tasa);
fprintf('      indice de fs %d (00 = 44.1 kHz), relleno %d, modo %d (11 = mono), original %d\n', ...
        bitand(floor(b(3)/4), 3), bitand(floor(b(3)/2), 1), floor(b(4)/64), bitand(floor(b(4)/4), 1));

% Variante con CRC-16
archCrc = fullfile(sal, sprintf('musica_%d_crc.mp3', tasa));
mp3_encode(X{2}(1 : min(numel(X{2}), 3*fs)), archCrc, tasa, struct('crc', true));
[~, ic] = mp3_decode(archCrc);
fprintf('    Con CRC-16 (3 s de musica): %d tramas, errores de CRC detectados al decodificar: %d\n', ic.nTramas, ic.errores.crc);

%% (b)(c) Decodificador propio, comparacion con la reconstruccion local y con otro decodificador
fprintf('(b)(c) Decodificacion:\n');
hayFF = (system('ffmpeg -version > NUL 2>&1') == 0) || (system('ffmpeg -version > /dev/null 2>&1') == 0);
for s = 1:3
    arch = fullfile(sal, sprintf('%s_%d.mp3', nombres{s}, tasa));
    wav  = fullfile(sal, sprintf('%s_%d_decodificado.wav', nombres{s}, tasa));
    tic;  [y, id] = mp3_decode(arch, wav);  t = toc;
    x    = X{s};
    yl   = reconstruir(INFO{s});                              % reconstruccion local del codificador
    n    = min(numel(y), numel(yl));
    eLoc = max(abs(y(1:n) - yl(1:n)));
    L    = n - ret - 2000;
    a    = x(2001 : L);   bq = y(2001 + ret : L + ret);
    fprintf('    %-13s: %d tramas, %d muestras, %.1f s de computo; errores: CRC %d, reserva %d, Huffman %d, sincronia %d\n', ...
            nombres{s}, id.nTramas, numel(y), t, id.errores.crc, id.errores.reserva, id.errores.desborde, id.errores.sinc);
    fprintf('        Diferencia maxima con la reconstruccion local del codificador: %.1e;  SNR respecto del original: %.2f dB\n', ...
            eLoc, 10*log10(sum(a.^2) / sum((a - bq).^2)));

    % Interoperabilidad 1: el decodificador de MP3 del sistema (audioread)
    try
        [z, fz] = audioread(arch);   z = z(:, 1);
        [dz, snrz] = comparar(y, z);
        fprintf('        audioread (decodificador del sistema): fs %d Hz, %d muestras, desfase %d, SNR entre decodificadores %.1f dB\n', ...
                fz, numel(z), dz, snrz);
    catch e
        fprintf('        audioread no pudo abrir el archivo: %s\n', e.message);
    end
    % Interoperabilidad 2: ffmpeg, si esta instalado
    if hayFF
        [est, msg] = system(sprintf('ffmpeg -v error -i "%s" -f null -', arch));
        if est == 0 && isempty(strtrim(msg)), msg = '(sin mensajes de error)'; end
        fprintf('        ffmpeg -v error: %s\n', strtrim(msg));
    end
end
if ~hayFF
    fprintf('    ffmpeg no esta instalado en esta PC: se omite "ffmpeg -v error -i salida.mp3 -f null -".\n');
end

%% (d) Errores de bit aleatorios en los datos principales
fprintf('(d) Errores de bit en los datos principales de musica_%d.mp3:\n', tasa);
arch = fullfile(sal, sprintf('musica_%d.mp3', tasa));
y0   = mp3_decode(arch);
fig  = figure('Name', 'P5d errores de bit', 'Position', [80 80 900 600]);
tiledlayout(fig, 2, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
bers = [1e-5 1e-4];
for k = 1:2
    archE = fullfile(sal, sprintf('musica_%d_ber%g.mp3', tasa, bers(k)));
    wavE  = fullfile(sal, sprintf('musica_%d_ber%g.wav', tasa, bers(k)));
    nE    = mp3_inyectar_errores(arch, archE, bers(k), 7);
    [ye, ie] = mp3_decode(archE, wavE);
    n   = min(numel(y0), numel(ye));
    e   = ye(1:n) - y0(1:n);
    eg  = sum(reshape(e(1 : 576*floor(n/576)).^2, 576, []), 1);      % energia del error por granulo
    sg  = sum(reshape(y0(1 : 576*floor(n/576)).^2, 576, []), 1);
    danados = eg > 1e-6 * max(sg);
    fprintf('    BER %.0e: %d bits invertidos; granulos danados %d de %d (%.1f %%); %.1f granulos danados por bit; desbordes de Huffman %d; SNR respecto del decodificado sin errores %.1f dB; pico de salida %.2f\n', ...
            bers(k), nE, sum(danados), numel(danados), 100*mean(danados), sum(danados)/max(nE, 1), ...
            ie.errores.desborde, 10*log10(sum(y0(1:n).^2) / max(sum(e.^2), realmin)), max(abs(ye)));
    nexttile;
    plot((0:n-1).'/fs, ye(1:n)); hold on;
    plot((0:n-1).'/fs, e); grid on; xlim([0 n/fs]);
    xlabel('Tiempo (s)'); ylabel('Amplitud');
    title(sprintf('Tasa de error de bit %.0e: senal decodificada y diferencia con la decodificacion limpia', bers(k)));
    legend('Decodificada con errores', 'Diferencia', 'Location', 'northoutside', 'Orientation', 'horizontal');
end
guardar(fig, sal, 'p5d_errores_de_bit');
fprintf('    Archivos para escuchar: musica_%d_ber1e-05.wav y musica_%d_ber0.0001.wav en %s\n', tasa, tasa, sal);
end

% -------------------------------------------------------------------------
function y = reconstruir(info)
% Reconstruccion local a partir de los granulos del codificador (sin pasar por el archivo).
cfg = info.cfg;
st  = mp3_state_init(cfg);
gi  = info.gi;
y   = zeros(576*numel(gi), 1);
for k = 1:numel(gi)
    bt = gi(k).block_type;
    xr = alias_reconstruction(mp3_descuantizar(gi(k), cfg), bt);
    [S, st]   = hybrid_imdct(xr, bt, st, cfg);
    [pcm, st] = polyphase_synthesis(S, st, cfg);
    y((k-1)*576 + (1:576)) = pcm;
end
end

function [d, snr] = comparar(y, z)
% Desfase d (muestras) de z respecto de y por correlacion cruzada, y SNR tras alinear.
% Con una senal periodica (el tono) el desfase puede salir corrido en un numero entero de periodos.
L  = min([numel(y), numel(z), 4*44100]);
NC = 2^nextpow2(2*L);
c  = real(ifft(fft(z(1:L), NC) .* conj(fft(y(1:L), NC))));
[~, k] = max(c);
d = k - 1;
if d > NC/2, d = d - NC; end
if d >= 0
    n = min(numel(y), numel(z) - d);   a = y(1:n);          b = z(1 + d : n + d);
else
    n = min(numel(y) + d, numel(z));   a = y(1 - d : n - d); b = z(1:n);
end
m = min(4096, floor(n/4));              % sin los extremos: el arranque y el final no son comparables
a = a(m+1 : n-m);   b = b(m+1 : n-m);
snr = 10*log10(sum(a.^2) / max(sum((a - b).^2), realmin));
end

function guardar(fig, carpeta, nombre)
ejes = findall(fig, 'Type', 'axes');
for k = 1:numel(ejes)
    try, ejes(k).Toolbar.Visible = 'off'; catch, end
end
drawnow;
exportgraphics(fig, fullfile(carpeta, [nombre '.pdf']), 'ContentType', 'image', 'Resolution', 300);
exportgraphics(fig, fullfile(carpeta, [nombre '.png']), 'Resolution', 200);
end
