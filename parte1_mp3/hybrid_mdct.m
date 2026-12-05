function [xr, st] = hybrid_mdct(S, blockType, st, cfg)
% HYBRID_MDCT  MDCT de las 32 subbandas de un granulo, con conmutacion de ventanas.
%   S         : 18x32 muestras de subbanda del granulo actual
%   blockType : 0 larga, 1 inicio, 2 corta, 3 parada
%   xr        : 576 coeficientes; la subbanda sb (base 0) ocupa xr(18*sb + (1:18)).
%               En bloque corto: xr(18*sb + 3*m + w + 1), m = linea 0..5, w = ventana 0..2
md = cfg.mdct;
S  = S .* md.inv;                 % inversion de frecuencia (subbandas impares)
xr = zeros(576, 1);
for sb = 1:32
    z   = [st.mdctPrev(:, sb); S(:, sb)];      % 18 anteriores + 18 actuales
    idx = (sb - 1) * 18;
    if blockType ~= 2
        % Bloque largo: ventana de 36 y MDCT de 18 lineas
        xr(idx + (1:18)) = md.CL * (md.win(:, blockType + 1) .* z);
    else
        % Bloque corto: tres MDCT de 6 lineas sobre z(7:18), z(13:24), z(19:30)
        for w = 0:2
            xr(idx + w + (1:3:18)) = md.CS * (md.winS .* z(6 + 6*w + (1:12)));
        end
    end
end
st.mdctPrev = S;
end
