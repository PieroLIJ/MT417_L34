function [gg, ix, r, nIt] = inner_loop(xra, bt, presupuesto, cfg, lineal)
% INNER_LOOP  Lazo interno: menor global_gain cuyos bits de Huffman caben en el presupuesto.
%   Por defecto usa busqueda binaria sobre 0..255; con lineal = true avanza de 1 en 1
%   desde el primer valor que no desborda (para comparar iteraciones, inciso b).
if nargin < 5, lineal = false; end
nIt = 0;
presupuesto = max(presupuesto, 0);

if lineal
    mx = max(xra);
    gg = max(0, ceil(210 + 4*log2(max(mx, realmin) / 8206^(4/3))));
    while gg <= 255
        nIt = nIt + 1;
        ix  = mp3_cuantizar(xra, gg);
        if max(ix) <= 8206
            r = huff_contar_bits(ix, bt, cfg);
            if r.ok && r.bits <= presupuesto, return; end
        end
        gg = gg + 1;
    end
else
    lo = 0;   hi = 255;   hay = false;
    while lo <= hi
        mid = floor((lo + hi) / 2);
        nIt = nIt + 1;
        ixm = mp3_cuantizar(xra, mid);
        vale = false;
        if max(ixm) <= 8206
            rm   = huff_contar_bits(ixm, bt, cfg);
            vale = rm.ok && rm.bits <= presupuesto;
        end
        if vale
            hay = true;   gg = mid;   ix = ixm;   r = rm;
            hi = mid - 1;
        else
            lo = mid + 1;
        end
    end
    if hay, return; end
end
% Sin solucion (caso extremo): todo a cero
gg = 255;
ix = zeros(576, 1);
r  = huff_contar_bits(ix, bt, cfg);
end
