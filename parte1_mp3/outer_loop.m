function [gi, st] = outer_loop(xr, psy, st, cfg)
% OUTER_LOOP  Lazos de control de tasa y distorsion de un granulo (Problema 4).
%   xr  : 576 coeficientes MDCT (salida de alias_reduction)
%   psy : salida de psymodel2 (usa blockType, pe, ratio y ratioS)
%   st  : estado; usa y actualiza la reserva de bits st.res
%   gi  : informacion del granulo (side info + valores cuantizados)
q  = cfg.q;
bt = psy.blockType;

% --- Presupuesto de bits: media por granulo + lo que presta la reserva segun la PE ---
rs    = st.res;
media = rs.meanBits;
extra = 0;
falta = 3.1*psy.pe - media;                       % bits que "pide" la entropia perceptual
if falta > 100, extra = min(falta, 0.6*rs.bits); end
sobra = rs.bits - 0.8*rs.max - extra;             % evita que la reserva se desborde
if sobra > 0, extra = extra + sobra; end
maxBits = floor(min([media + extra, 4095, media + rs.bits]));

% --- Orden de codificacion, bandas y distorsion admisible xmin ---
if bt == 2
    xo = xr(q.ordC);   bnd = q.bandS;   idx = q.idxS;   nsf = 36;
    rS = psy.ratioS.';                             % (ventana, sfb) -> sfb*3 + ventana
    rt = [rS(:); psy.ratioS(12, :).'];
    lim = [15*ones(18, 1); 7*ones(18, 1)];
else
    xo = xr;           bnd = q.bandL;   idx = q.idxL;   nsf = 21;
    rt = [psy.ratio; psy.ratio(21)];
    lim = [15*ones(11, 1); 7*ones(10, 1)];
end
xa   = abs(xo);
nb   = size(bnd, 1);
bw   = bnd(:, 2) - bnd(:, 1);
en   = accumarray(idx, xa.^2, [nb 1]);
xmin = rt .* en ./ bw;                             % ruido admisible por linea en cada banda

gi = struct('block_type', bt, 'scalefac', zeros(nsf, 1), 'preflag', 0, 'scalefac_scale', 0, ...
            'global_gain', 210, 'scalefac_compress', 0, 'part2_length', 0, 'part2_3_length', 0, ...
            'big_values', 0, 'count1', 0, 'count1table_select', 0, 'table_select', [0 0 0], ...
            'region0_count', 0, 'region1_count', 0, 'ix', zeros(576, 1), 'sgn', xo < 0, ...
            'over', 0, 'iters', 0, 'parada', 'silencio', 'nmr', zeros(nb, 1), 'nmr0', zeros(nb, 1), ...
            'xmin', xmin, 'pe', psy.pe, 'max_bits', maxBits, 'scfsi_ahorro', 0);

if max(xa) > 0
    sf  = zeros(nsf, 1);   pre = 0;   scl = 0;
    mejor  = [Inf Inf];
    parada = 'max_iter';
    for it = 1:60
        % Amplificacion por banda: 2^(sfm * (scalefac + preflag*pretab))
        sfm = 0.5 + 0.5*scl;
        ex  = zeros(nb, 1);   ex(1:nsf) = sf;
        if pre, ex(1:22) = ex(1:22) + q.pretab; end
        amp = 2.^(sfm * ex(idx));

        % Lazo interno: global_gain que cumple el presupuesto
        [comp, p2]  = escalas_part2(sf, bt, []);
        [gg, ix, r] = inner_loop(xa .* amp, bt, maxBits - p2, cfg);

        % Distorsion por banda con la recuantificacion de la ec. (10)
        paso = 2^((gg - 210) / 4);
        xh   = ix.^(4/3) * paso ./ amp;
        dist = accumarray(idx, (xa - xh).^2, [nb 1]) ./ bw;
        nmr  = zeros(nb, 1);   k = xmin > 0;   nmr(k) = dist(k) ./ xmin(k);
        over = (dist > xmin) & (en > 0);
        nov  = sum(over(1:nsf));
        if it == 1, nmr0 = nmr; end

        % Se conserva la mejor iteracion: menos bandas sobre el umbral y menor NMR maxima
        crit = [nov, max(nmr(1:nsf))];
        if crit(1) < mejor(1) || (crit(1) == mejor(1) && crit(2) < mejor(2))
            mejor = crit;
            gi.scalefac = sf;            gi.preflag = pre;          gi.scalefac_scale = scl;
            gi.global_gain = gg;         gi.scalefac_compress = comp;
            gi.part2_length = p2;        gi.part2_3_length = p2 + r.bits;
            gi.big_values = r.big_values;   gi.count1 = r.count1;
            gi.count1table_select = r.count1table_select;
            gi.table_select = r.table_select;
            gi.region0_count = r.region0_count;   gi.region1_count = r.region1_count;
            gi.ix = ix;   gi.over = nov;   gi.nmr = nmr;
        end

        % Condicion de parada 1: ninguna banda supera la distorsion admisible
        if nov == 0, parada = 'sin_distorsion'; break; end

        % Preenfasis: si las cuatro bandas superiores (17 a 20) superan el umbral
        if bt ~= 2 && ~pre && all(over(18:21)), pre = 1; end

        % Amplifica (sube el factor de escala) las bandas con distorsion excesiva
        sf2 = sf;
        sf2(over(1:nsf)) = sf2(over(1:nsf)) + 1;

        % Condicion de parada 2: todas las bandas estan amplificadas
        if all(sf2 > 0), parada = 'todas_amplificadas'; break; end

        % Condicion de parada 3: se supera el maximo que permite scalefac_compress
        if any(sf2 > lim)
            if scl == 0
                scl = 1;                          % pasa de pasos de 3 dB a pasos de 6 dB
                sf2 = floor((sf2 + 1) / 2);
                if any(sf2 > lim), parada = 'limite_factor_escala'; break; end
            else
                parada = 'limite_factor_escala'; break;
            end
        end
        sf = sf2;
    end
    gi.iters  = it;
    gi.parada = parada;
    gi.nmr0   = nmr0;
end

% Actualiza la reserva: lo que no se usa se guarda
st.res.bits = st.res.bits + media - gi.part2_3_length;
end
