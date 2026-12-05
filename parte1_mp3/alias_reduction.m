function xr = alias_reduction(xr, blockType)
% ALIAS_REDUCTION  Ocho mariposas en cada una de las 31 fronteras entre subbandas (ec. 9).
%   Solo se aplica a granulos de bloque largo (tipos 0, 1 y 3).
if blockType == 2, return; end
ci = [-0.6 -0.535 -0.33 -0.185 -0.095 -0.041 -0.0142 -0.0037];
cs = 1  ./ sqrt(1 + ci.^2);
ca = ci ./ sqrt(1 + ci.^2);
for s = 1:31
    for i = 0:7
        ia = 18*s - i;            % x[18s-1-i] en base 1 (ultima linea de la subbanda s-1)
        ib = 18*s + i + 1;        % x[18s+i]   en base 1 (primera linea de la subbanda s)
        a  = xr(ia);   b = xr(ib);
        xr(ia) = a*cs(i+1) + b*ca(i+1);
        xr(ib) = b*cs(i+1) - a*ca(i+1);
    end
end
end
