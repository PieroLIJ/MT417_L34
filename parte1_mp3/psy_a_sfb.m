function [en, thm] = psy_a_sfb(eb, thr, tab)
% PSY_A_SFB  Pasa energia y umbral de particiones a bandas de factores de escala.
%   tab: filas [cbw bu bo w1 w2] de la norma (bu, bo en base 0).
n   = size(tab, 1);
en  = zeros(n, 1);
thm = zeros(n, 1);
for sb = 1:n
    bu = tab(sb, 2) + 1;   bo = tab(sb, 3) + 1;     % a base 1
    w1 = tab(sb, 4);       w2 = tab(sb, 5);
    en(sb)  = w1*eb(bu)  + w2*eb(bo)  + sum(eb(bu+1 : bo-1));
    thm(sb) = w1*thr(bu) + w2*thr(bo) + sum(thr(bu+1 : bo-1));
end
end
