function [A, st] = psy_analizar(seg, st, cfg)
% PSY_ANALIZAR  Nucleo del modelo psicoacustico II sobre 1024 muestras.
%   seg : 1024 muestras en escala PCM de 16 bits, centradas en el granulo
%   A   : estructura con todos los resultados intermedios (incisos b-e)
p   = cfg.psy;
seg = seg(:);

%% (b) FFT larga (1024) y tres FFT cortas (256), con ventana de Hann
X  = fft(p.wL .* seg);    X = X(1:513);
Xs = zeros(129, 3);
for s = 1:3
    v = fft(p.wS .* seg(p.offCortos(s) + (1:256)));
    Xs(:, s) = v(1:129);
end
energy = abs(X).^2;                       % r^2 por linea

% Impredictibilidad c por linea de la FFT larga:
%   lineas 0..5     -> FFT larga actual y las de los dos granulos previos
%   lineas 6..205   -> FFT cortas (linea corta k = 2..51, cada una vale para 4 largas);
%                      el bloque corto 3 se predice con los bloques 2 y 1
%   lineas 206..512 -> c = 0.4 fijo
cw = 0.4 * ones(513, 1);
cw(1:6)    = psy_impred(X(1:6), st.psy.X1, st.psy.X2);
st.psy.X2  = st.psy.X1;
st.psy.X1  = X(1:6);
k          = (3:52).';                    % lineas cortas 2..51 en base 1
cs         = psy_impred(Xs(k, 3), Xs(k, 2), Xs(k, 1));
cw(7:206)  = repelem(cs, 4);

%% (c) Energia e impredictibilidad por particion, dispersion y tonalidad
eb  = accumarray(p.partL, energy(1:465), [63 1]);                % e_b
cb  = accumarray(p.partL, cw(1:465) .* energy(1:465), [63 1]);   % c_b
ecb = p.s3L * eb;                                                % convolucion con la dispersion
ctb = p.s3L * cb;

cbb     = ones(63, 1);
ok      = ecb > 0;
cbb(ok) = max(ctb(ok) ./ ecb(ok), 0.01);
tb      = min(max(-0.299 - 0.43*log(cbb), 0), 1);     % indice de tonalidad en [0,1]
snr     = max(p.minval, 29*tb + 6*(1 - tb));          % SNR exigida en dB

%% (d) Umbral por particion, control de pre-eco y umbral absoluto
if p.usarNormTabla, nrm = p.norm; else, nrm = p.normCalcL; end
nb = ecb .* nrm .* 10.^(-snr/10);
if p.controlPreEco
    thr = max(p.qthr, min(nb, min(2*st.psy.nb1, 16*st.psy.nb2)));
else
    thr = max(p.qthr, nb);
end
st.psy.nb2 = st.psy.nb1;
st.psy.nb1 = nb;

% Paso a bandas de factores de escala: SMR y relacion umbral/energia
[en, thm]  = psy_a_sfb(eb, thr, p.sfbL);
ratio      = min(thm ./ max(en, 1e-20), 1e10);     % si no hay energia, todo queda enmascarado

%% (e) Entropia perceptual
pe = -sum(p.nl .* min(0, log((thr + 1) ./ (eb + 1))));

%% Umbrales de bloque corto (3 bloques x 12 bandas)
ratioS = zeros(12, 3);
for s = 1:3
    es   = abs(Xs(:, s)).^2;
    ebs  = accumarray(p.partS, es(1:109), [39 1]);
    ecs  = p.s3S * ebs;
    thrs = max(p.qthr_s, ecs .* p.norm_s .* 10.^(p.snr_s/10));
    [e2, t2] = psy_a_sfb(ebs, thrs, p.sfbS);
    ratioS(:, s) = min(t2 ./ max(e2, 1e-20), 1e10);
end

A = struct('energy', energy, 'cw', cw, 'eb', eb, 'cb', cb, 'ecb', ecb, 'ctb', ctb, ...
           'tb', tb, 'snr', snr, 'nb', nb, 'thr', thr, 'pe', pe, 'en', en, 'thm', thm, ...
           'ratio', ratio, 'ratioS', ratioS);
A.smr = 10*log10(max(en, 1e-30) ./ max(thm, 1e-30));     % SMR por banda, en dB
end
