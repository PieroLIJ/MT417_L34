function [y, st] = banco_sintesis_senal(S, cfg, st)
% BANCO_SINTESIS_SENAL  Reconstruye la senal a partir de todas las muestras de subbanda.
if nargin < 3, st = mp3_state_init(cfg); end
nGr = floor(size(S, 1) / 18);
y   = zeros(576*nGr, 1);
for g = 1:nGr
    [pcm, st] = polyphase_synthesis(S((g-1)*18 + (1:18), :), st, cfg);
    y((g-1)*576 + (1:576)) = pcm;
end
end
