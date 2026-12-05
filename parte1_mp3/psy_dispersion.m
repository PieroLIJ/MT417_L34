function s3 = psy_dispersion(bval)
% PSY_DISPERSION  Funcion de dispersion de la norma entre particiones.
%   s3(i,j): cuanto de la energia de la particion j (enmascarante) llega a la
%   particion i (enmascarada). bval = valor medio en Bark de cada particion.
n  = numel(bval);
s3 = zeros(n);
for i = 1:n
    for j = 1:n
        tx = (bval(i) - bval(j)) * 1.05;
        if tx >= 0.5 && tx <= 2.5
            x = 8 * ((tx - 0.5)^2 - 2*(tx - 0.5));
        else
            x = 0;
        end
        tx = tx + 0.474;
        ty = 15.811389 + 7.5*tx - 17.5*sqrt(1 + tx^2);     % en dB
        if ty > -60
            s3(i, j) = 10^((x + ty) / 10);
        end
    end
end
end
