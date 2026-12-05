function xr = alias_reconstruction(xr, blockType)
% ALIAS_RECONSTRUCTION  Mariposas del decodificador: la transpuesta de las del codificador.
if blockType == 2, return; end
ci = [-0.6 -0.535 -0.33 -0.185 -0.095 -0.041 -0.0142 -0.0037];
cs = 1  ./ sqrt(1 + ci.^2);
ca = ci ./ sqrt(1 + ci.^2);
for s = 1:31
    for i = 0:7
        ia = 18*s - i;
        ib = 18*s + i + 1;
        a  = xr(ia);   b = xr(ib);
        xr(ia) = a*cs(i+1) - b*ca(i+1);
        xr(ib) = b*cs(i+1) + a*ca(i+1);
    end
end
end
