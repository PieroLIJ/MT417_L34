function [pcm, st] = polyphase_synthesis(S, st, cfg)
% POLYPHASE_SYNTHESIS  Banco polifasico de sintesis de la norma.
%   S   : 18x32 muestras de subbanda de un granulo
%   st  : estado; usa st.V (1024x1)
%   pcm : 576 muestras reconstruidas
pcm = zeros(576, 1);

for t = 1:18
    % 1) Corrimiento de la FIFO V en 64 posiciones
    st.V(65:1024) = st.V(1:960);

    % 2) Matrizado: V[i] = sum_{k=0}^{31} N[i][k] S[k],  i = 0..63
    st.V(1:64) = cfg.N * S(t, :).';

    % 3) Vector U de 512 valores
    U = zeros(512, 1);
    for i = 0:7
        U(64*i      + (1:32)) = st.V(128*i      + (1:32));
        U(64*i + 32 + (1:32)) = st.V(128*i + 96 + (1:32));
    end

    % 4) Enventanado W[i] = D[i] U[i] y  5) 32 salidas: sum_{i=0}^{15} W[j + 32 i]
    W = U .* cfg.D;
    pcm((t-1)*32 + (1:32)) = sum(reshape(W, 32, 16), 2);
end
end
