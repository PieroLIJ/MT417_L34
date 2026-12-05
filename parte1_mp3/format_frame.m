function [bits, st, tr] = format_frame(gi, st, cfg)
% FORMAT_FRAME  Formatea una trama: cabecera, CRC opcional, informacion lateral y datos principales.
%   gi   : los dos granulos de la trama (salida de outer_loop)
%   bits : bits de las tramas que ya quedaron completas (puede venir vacio o traer mas de una).
%          Con la reserva de bits, los datos de una trama empiezan en el espacio libre de las
%          anteriores, asi que una trama solo se emite cuando su hueco esta lleno.
%   tr   : datos de la trama (gi final, scfsi, relleno, main_data_begin, bytes)
rs = st.res;
[gi, scfsi, relleno, st] = reserva_fin_trama(gi, st, cfg);
tr = struct('gi', gi, 'scfsi', scfsi, 'relleno', relleno, 'mdb', rs.mainDataBegin, 'nbytes', rs.nbytes);

% --- Cabecera de 32 bits ---
idxTasa = find(cfg.tasas == cfg.bitrate) - 1;
cab = campos_a_bits( ...
    [4095 1 1 1-cfg.crc idxTasa 0 rs.padding 0 3 0 0 1 0], ...
    [  12 1 2     1        4    2     1      1 2 2 1 1 2]);
%   sincronia, ID (MPEG-1), capa (III), proteccion, tasa, fs (44.1 kHz), relleno, privado,
%   modo (mono), extension de modo, copyright, original, enfasis

% --- Informacion lateral (136 bits en mono) ---
v = [rs.mainDataBegin 0 scfsi];
n = [9 5 1 1 1 1];
for gr = 1:2
    g = gi(gr);
    v = [v, g.part2_3_length, g.big_values, g.global_gain, g.scalefac_compress];   %#ok<AGROW>
    n = [n, 12, 9, 8, 4];                                                          %#ok<AGROW>
    if g.block_type == 0
        v = [v, 0, g.table_select, g.region0_count, g.region1_count];             %#ok<AGROW>
        n = [n, 1, 5 5 5, 4, 3];                                                   %#ok<AGROW>
    else            % window_switching_flag, block_type, mixed_block_flag, 2 tablas, 3 subblock_gain
        v = [v, 1, g.block_type, 0, g.table_select(1:2), 0 0 0];                   %#ok<AGROW>
        n = [n, 1, 2, 1, 5 5, 3 3 3];                                              %#ok<AGROW>
    end
    v = [v, g.preflag, g.scalefac_scale, g.count1table_select];                    %#ok<AGROW>
    n = [n, 1, 1, 1];                                                              %#ok<AGROW>
end
lat = campos_a_bits(v, n);
assert(numel(lat) == 136, 'Informacion lateral de tamano incorrecto');

if cfg.crc
    crc = campos_a_bits(crc16_mp3([cab(17:32); lat]), 16);
else
    crc = zeros(0, 1);
end

% --- Datos principales: factores de escala + Huffman de cada granulo + relleno ---
datos = [bits_granulo(gi(1), [], cfg); bits_granulo(gi(2), scfsi, cfg); zeros(relleno, 1)];
assert(mod(numel(datos), 8) == 0, 'Los datos principales de la trama deben ocupar bytes enteros');

% --- Cola de salida ---
st.bs.main        = [st.bs.main; datos];
st.bs.hdr{end+1}  = [cab; crc; lat];
st.bs.slot(end+1) = rs.slotBits;
bits = zeros(0, 1);
while ~isempty(st.bs.slot) && numel(st.bs.main) >= st.bs.slot(1)
    bits = [bits; st.bs.hdr{1}; st.bs.main(1 : st.bs.slot(1))];                    %#ok<AGROW>
    st.bs.main = st.bs.main(st.bs.slot(1) + 1 : end);
    st.bs.hdr(1)  = [];
    st.bs.slot(1) = [];
end
end

% -------------------------------------------------------------------------
function b = bits_granulo(g, scfsi, cfg)
hu    = cfg.huf;
slen1 = [0 0 0 0 3 1 1 1 2 2 2 3 3 3 4 4];
slen2 = [0 1 2 3 0 1 2 3 1 2 3 1 2 3 2 3];
s1 = slen1(g.scalefac_compress + 1);
s2 = slen2(g.scalefac_compress + 1);

% Factores de escala (part2)
if g.block_type ~= 2
    n = [s1*ones(11, 1); s2*ones(10, 1)];
    if ~isempty(scfsi)                         % grupos que el granulo 2 no transmite
        grupos = [1 6; 7 11; 12 16; 17 21];
        for k = 1:4
            if scfsi(k), n(grupos(k,1) : grupos(k,2)) = 0; end
        end
    end
else
    n = [s1*ones(18, 1); s2*ones(18, 1)];
end
b = campos_a_bits(g.scalefac, n);
assert(numel(b) == g.part2_length, 'part2_length no coincide con los bits escritos');

% big_values: cada par se escribe como codigo, [linbits x], [signo x], [linbits y], [signo y]
bigv     = 2*g.big_values;
[r1, r2] = huff_regiones(g, cfg);
lims     = [0, min(r1, bigv), min(r2, bigv), bigv];
V = zeros(0, 1);   N = zeros(0, 1);
for reg = 1:3
    t = g.table_select(reg);
    if lims(reg+1) <= lims(reg) || t == 0, continue; end
    i1 = (lims(reg)+1 : 2 : lims(reg+1)).';
    ax = g.ix(i1);       ay = g.ix(i1 + 1);
    L  = hu.len{t+1};    K  = hu.cod{t+1};    lin = hu.linbits(t+1);
    k  = sub2ind(size(L), min(ax, 15) + 1, min(ay, 15) + 1);
    Vr = [K(k), max(ax - 15, 0), double(g.sgn(i1)), max(ay - 15, 0), double(g.sgn(i1 + 1))];
    Nr = [L(k), lin*(ax > 14),   double(ax > 0),    lin*(ay > 14),   double(ay > 0)];
    V  = [V; reshape(Vr.', [], 1)];            %#ok<AGROW>
    N  = [N; reshape(Nr.', [], 1)];            %#ok<AGROW>
end

% count1: codigo de la cuadrupla y un bit de signo por cada valor no nulo
if g.count1 > 0
    j  = bigv + (1 : 4*g.count1);
    q4 = reshape(g.ix(j), 4, []).';
    s4 = reshape(double(g.sgn(j)), 4, []).';
    p  = 8*q4(:,1) + 4*q4(:,2) + 2*q4(:,3) + q4(:,4) + 1;
    L  = hu.len{33 + g.count1table_select};
    K  = hu.cod{33 + g.count1table_select};
    Vr = [reshape(K(p), [], 1), s4];
    Nr = [reshape(L(p), [], 1), double(q4 > 0)];
    V  = [V; reshape(Vr.', [], 1)];
    N  = [N; reshape(Nr.', [], 1)];
end
b = [b; campos_a_bits(V, N)];
assert(numel(b) == g.part2_3_length, 'part2_3_length no coincide con los bits escritos');
end
