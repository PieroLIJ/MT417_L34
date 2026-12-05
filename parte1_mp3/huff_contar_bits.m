function r = huff_contar_bits(ix, bt, cfg)
% HUFF_CONTAR_BITS  Divide el espectro cuantizado y cuenta los bits de Huffman.
%   ix : 576 valores absolutos en el orden de codificacion
%   bt : block_type (0 larga, 1 inicio, 2 corta, 3 parada)
%   r  : big_values, count1, tablas y regiones elegidas, y r.bits (sin factores de escala).
%        r.ok = false si algun valor no se puede representar.
h = cfg.huf;
r = struct('ok', true, 'bits', 0, 'big_values', 0, 'count1', 0, 'count1table_select', 0, ...
           'table_select', [0 0 0], 'region0_count', 0, 'region1_count', 0);

% --- Zona de ceros: pares nulos al final ---
i = 576;
while i > 1 && ix(i) == 0 && ix(i-1) == 0
    i = i - 2;
end
% --- Zona count1: cuadruplas con valores 0 o 1 ---
c1 = 0;
while i > 3 && max(ix(i-3 : i)) <= 1
    c1 = c1 + 1;
    i  = i - 4;
end
bigv         = i;                    % numero de lineas de big_values (par)
r.big_values = bigv / 2;
r.count1     = c1;

if c1 > 0
    q4 = reshape(ix(bigv+1 : bigv+4*c1), 4, c1);
    p  = 8*q4(1,:) + 4*q4(2,:) + 2*q4(3,:) + q4(4,:) + 1;
    cb = [sum(h.c1len(1, p)), sum(h.c1len(2, p))] + sum(q4(:));     % + 1 bit de signo por valor no nulo
    [r.bits, k]          = min(cb);
    r.count1table_select = k - 1;
end
if bigv == 0, return; end

% --- Zona big_values: coste de cada par con cada tabla ---
x = ix(1:2:bigv);   y = ix(2:2:bigv);
if max(max(x), max(y)) > 8206, r.ok = false; return; end
P   = h.HL2(min(x, 15) + 16*min(y, 15) + 1, :);            % nPares x nTablas
P   = P + ((x > 14) + (y > 14)) * h.lin;                   % bits de escape (linbits)
mx  = max(x, y);
P(mx > h.vmax) = h.GRANDE;                                 % la tabla no llega a ese valor
C   = [zeros(1, size(P, 2)); cumsum(P, 1)];                % coste acumulado

% Posibles fronteras de region (en lineas) y mejor tabla entre cada par de fronteras
if bt == 0
    e = min(cfg.sfbLargo(:), bigv);                        % 23 fronteras
else
    e = [0; min(36, bigv); bigv];
end
D  = C(e/2 + 1, :);                                        % nFronteras x nTablas
nE = numel(e);
[BB, TT] = min(reshape(D, 1, nE, []) - reshape(D, nE, 1, []), [], 3);   % BB(a,b): bits de [e(a), e(b))

if bt == 0
    mejor = Inf;
    for r0 = 0:15
        k1 = r0 + 2;
        for r1 = 0:7
            k2  = min(r0 + r1 + 2, 22) + 1;
            tot = BB(1, k1) + BB(k1, k2) + BB(k2, 23);
            if tot < mejor
                mejor = tot;
                r.region0_count = r0;   r.region1_count = r1;
                ts = [TT(1, k1), TT(k1, k2), TT(k2, 23)];
            end
        end
        if e(k1) >= bigv, break; end
    end
    r.table_select = h.tabs(ts);
else
    mejor          = BB(1, 2) + BB(2, 3);
    r.table_select = [h.tabs([TT(1, 2), TT(2, 3)]), 0];
    if bt == 2, r.region0_count = 8; else, r.region0_count = 7; end
end
if mejor >= h.GRANDE, r.ok = false; return; end
r.bits = r.bits + mejor + sum(x > 0) + sum(y > 0);         % + bits de signo
end
