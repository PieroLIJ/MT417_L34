function [S, st] = banco_analisis_senal(x, cfg, st)
% BANCO_ANALISIS_SENAL  Entramado + banco de analisis sobre una senal completa.
%   Trama = 1152 muestras = 2 granulos de 576 = 2 x 18 bloques de 32.
%   S : (36*nFr) x 32, una fila por instante de subbanda.
if nargin < 3, st = mp3_state_init(cfg); end
x   = x(:);
nFr = floor(numel(x) / 1152);
S   = zeros(36*nFr, 32);
for fr = 1:nFr
    pcm = x((fr-1)*1152 + (1:1152));
    for gr = 1:2
        [Sg, st] = polyphase_analysis(pcm, gr, st, cfg);
        fila = (fr-1)*36 + (gr-1)*18;
        S(fila + (1:18), :) = Sg;
    end
end
end
