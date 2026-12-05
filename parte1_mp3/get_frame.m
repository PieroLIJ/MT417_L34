function pcm = get_frame(x, fr, cfg)
% GET_FRAME  Trama fr (base 1): 1152 muestras + cfg.delay de adelanto.
%   Rellena con ceros si la senal se acaba.
a   = (fr - 1) * 1152;
L   = 1152 + cfg.delay;
pcm = zeros(L, 1);
n   = min(L, numel(x) - a);
if n > 0
    pcm(1:n) = x(a + (1:n));
end
end
