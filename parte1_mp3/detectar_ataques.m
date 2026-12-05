function atq = detectar_ataques(x, fs)
% DETECTAR_ATAQUES  Muestra aproximada de cada ataque de una senal.
%   Criterio: la energia de un tramo de 1.5 ms supera en mas de 15 dB la media de los 15 ms
%   anteriores; separacion minima de 100 ms. Se afina con la primera muestra que supera
%   5 veces el valor eficaz del fondo.
B   = 64;
nB  = floor(numel(x) / B);
env = sum(reshape(x(1:nB*B), B, nB).^2, 1).';
atq = zeros(0, 1);
ult = -inf;
for k = 11:nB
    ref = mean(env(k-10 : k-1)) + 1e-12;
    if env(k) > 31.6*ref && (k - ult) * B > 0.1*fs
        seg = x((k-2)*B + 1 : k*B);
        j   = find(abs(seg) > 5*sqrt(ref/B), 1);
        if isempty(j), j = B + 1; end
        atq(end+1, 1) = (k-2)*B + j;  %#ok<AGROW>
        ult = k;
    end
end
end
