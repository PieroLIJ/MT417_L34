function c = psy_impred(X, X1, X2)
% PSY_IMPRED  Medida de impredictibilidad, ecuacion (4) de la guia.
%   X  : lineas complejas del bloque actual (t)
%   X1 : las mismas lineas en el bloque anterior (t-1)
%   X2 : en el bloque de hace dos (t-2)
r   = abs(X);   r1 = abs(X1);   r2 = abs(X2);
rp  = 2*r1 - r2;                       % magnitud predicha  r^
php = 2*angle(X1) - angle(X2);         % fase predicha      phi^
Xp  = rp .* exp(1i * php);             % linea predicha en forma compleja
den = r + abs(rp);
c   = zeros(size(r));
ok  = den > 0;
c(ok) = abs(X(ok) - Xp(ok)) ./ den(ok);   % distancia euclidea / (r + |r^|)
end
