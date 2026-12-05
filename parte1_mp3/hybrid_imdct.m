function [S, st] = hybrid_imdct(xr, blockType, st, cfg)
% HYBRID_IMDCT  IMDCT, enventanado, solapamiento y suma, e inversion de frecuencia.
%   Devuelve las 18x32 muestras de subbanda (con un granulo de retardo).
md = cfg.mdct;
S  = zeros(18, 32);
for sb = 1:32
    X = xr((sb - 1)*18 + (1:18));
    if blockType ~= 2
        y = md.win(:, blockType + 1) .* (md.CLi * X);
    else
        y = zeros(36, 1);
        for w = 0:2
            pos    = 6 + 6*w + (1:12);
            y(pos) = y(pos) + md.winS .* (md.CSi * X(w + (1:3:18)));
        end
    end
    S(:, sb)           = y(1:18) + st.imdctOv(:, sb);   % solapamiento y suma
    st.imdctOv(:, sb)  = y(19:36);
end
S = S .* md.inv;                  % deshace la inversion de frecuencia
end
