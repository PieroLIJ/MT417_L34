function [S, st] = polyphase_analysis(pcm, gr, st, cfg)
% POLYPHASE_ANALYSIS  Banco polifasico de analisis de 32 subbandas (ec. 1).
%   pcm : trama de 1152 muestras (o mas, si trae adelanto)
%   gr  : granulo, 1 o 2 (576 muestras cada uno)
%   st  : estado; usa st.fifo (512x1)
%   S   : 18x32, fila = instante de subbanda, columna = subbanda m+1
pcm  = pcm(:);
S    = zeros(18, 32);
base = (gr - 1) * 576;                     % donde empieza el granulo en la trama

for t = 1:18                               % 18 bloques de 32 muestras = 576
    nuevas = pcm(base + (t-1)*32 + (1:32));

    % 1) Actualizacion de la FIFO: las 480 mas antiguas se corren 32 lugares
    %    y las 32 nuevas entran invertidas (la mas reciente queda en X[0]).
    st.fifo(33:512) = st.fifo(1:480);
    st.fifo(1:32)   = nuevas(32:-1:1);

    % 2) Enventanado: Z[i] = C[i] X[i]
    Z = cfg.C .* st.fifo;

    % 3) Sumas parciales: Y[k] = sum_{j=0}^{7} Z[k + 64 j]
    Y = sum(reshape(Z, 64, 8), 2);

    % 4) Matrizado: S[m] = sum_{k=0}^{63} M[m][k] Y[k]
    S(t, :) = (cfg.M * Y).';
end
end
