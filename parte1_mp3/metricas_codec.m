function m = metricas_codec(x, y, cfg)
% METRICAS_CODEC  SNR global, SNR segmentada y relacion ruido a mascara (NMR) media.
%   x, y : original y decodificada, ya alineadas y del mismo largo (escala +-1)
%   m.snr     : SNR global en dB
%   m.snrseg  : media de la SNR por tramos de 1024 muestras (23 ms), acotada a [-10, 80] dB,
%               sin contar los tramos en silencio (mas de 50 dB por debajo del mas fuerte)
%   m.nmr     : NMR media en dB (ruido de codificacion / umbral de enmascaramiento del
%               modelo psicoacustico II), promediada sobre particiones y granulos
%   m.nmrPos  : porcentaje de granulos con NMR > 0 dB (ruido por encima del umbral)
x = x(:);   y = y(:);
n = 1024 * floor(numel(x) / 1024);
x = x(1:n);   y = y(1:n);   e = y - x;

m.snr = 10*log10(sum(x.^2) / max(sum(e.^2), realmin));

Px = sum(reshape(x, 1024, []).^2, 1);
Pe = sum(reshape(e, 1024, []).^2, 1);
ok = Px > 1e-5 * max(Px);
sg = 10*log10(Px(ok) ./ max(Pe(ok), realmin));
m.snrseg = mean(min(max(sg, -10), 80));

% NMR: mismo analisis que el Problema 2 (FFT de 1024 con Hann, 63 particiones)
p   = cfg.psy;
st  = mp3_state_init(cfg);
nG  = floor((n - 1024) / 576) + 1;
nmr = zeros(nG, 1);   pot = zeros(nG, 1);
for g = 1:nG
    j  = (g-1)*576 + (1:1024);
    [A, st] = psy_analizar(p.escala * x(j), st, cfg);
    E  = fft(p.wL .* (p.escala * e(j)));
    nb = accumarray(p.partL, abs(E(1:465)).^2, [63 1]);     % ruido por particion
    nmr(g) = 10*log10(mean(nb ./ A.thr) + 1e-12);
    pot(g) = sum(A.eb);
end
ok = pot > 1e-5 * max(pot);   ok(1:min(3, nG)) = false;     % sin silencios ni arranque
m.nmr    = mean(nmr(ok));
m.nmrPos = 100 * mean(nmr(ok) > 0);
end
