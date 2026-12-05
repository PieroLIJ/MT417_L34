% Problema 13 (MATLAB): DWT por lifting (Haar y db2), bandas por nivel, eliminacion de ruido de Donoho-Johnstone
% y compresor por umbralado + cuantificacion uniforme + entropia (curva tasa-distorsion vs ADPCM).
% Salidas en datos/resultados/p13 (consola, figuras PNG y WAV para escuchar).
clear; close all; clc;
aqui = fileparts(mfilename('fullpath')); addpath(aqui);
raiz = fileparts(fileparts(aqui));
dat  = fullfile(raiz,'datos'); out = fullfile(dat,'resultados','p13'); if ~exist(out,'dir'), mkdir(out); end
diary off; diary(fullfile(out,'p13_consola.txt'));
FS = 16000; N = 1024; J = 5; rng(13);
idx = {1:32, 33:64, 65:128, 129:256, 257:512, 513:1024};
nom = {'a5','d5','d4','d3','d2','d1'};

%% (b) Reconstruccion perfecta, Parseval y momentos nulos
fprintf('PROBLEMA 13(b): DWT por lifting, J = %d, tramas de %d muestras\n', J, N);
x = randn(N,1); r = (1:N)';
for t = {'haar','db2'}
    tipo = t{1};
    c = dwt_f(x,J,tipo); y = idwt_f(c,J,tipo);
    cr = dwt_f(r,J,tipo);
    fprintf(' %-5s error de reconstruccion %.2e | energia coef/senal = %.15f | d1 de una rampa (interior): %.2e\n', ...
        tipo, max(abs(y-x)), sum(c.^2)/sum(x.^2), max(abs(cr(N/2+3:N-2))));
end

%% (c) Bandas por nivel y energia de una cancion
fprintf('\nPROBLEMA 13(c): bandas a fs = %d Hz\n', FS);
f = FS ./ (2 .^ (1:J+1));
for k = 1:J, fprintf('  d%d : %6.0f - %6.0f Hz  (%d coef/trama)\n', k, f(k+1), f(k), N/2^k); end
fprintf('  a%d : %6.0f - %6.0f Hz  (%d coef/trama)\n', J, 0, f(J+1), N/2^J);
[m,fm] = audioread(fullfile(dat,'musica.wav')); m = m(:,1);
if fm ~= FS, m = resample(m,FS,fm); end
m = m(1:min(end,20*FS)); m = m/max(abs(m))*0.9;
nf = floor(numel(m)/N); E = zeros(6,nf);
for k = 1:nf
    c = dwt_f(m((k-1)*N+(1:N)),J,'db2');
    for b = 1:6, E(b,k) = mean(c(idx{b}).^2)*numel(idx{b})/N; end   % aporte de cada banda a la potencia de la trama
end
Edb = 10*log10(E+1e-12);
fprintf(' Aporte medio de cada banda a la potencia de la trama (musica.wav, db2):\n');
for b = 1:6, fprintf('  %s : %6.1f dB  (%.1f %% de la potencia)\n', nom{b}, 10*log10(mean(E(b,:))), 100*mean(E(b,:))/sum(mean(E,2))); end
figure('Position',[100 100 900 380]);
subplot(1,2,1); imagesc((0:nf-1)*N/FS, 1:6, Edb); set(gca,'YTick',1:6,'YTickLabel',nom); axis xy; colorbar; xlabel('t (s)'); title('Energia por nivel (dB)');
subplot(1,2,2); bar(10*log10(mean(E,2))); set(gca,'XTickLabel',nom); ylabel('dB'); title('Energia media por banda'); grid on;
print('-dpng','-r150',fullfile(out,'p13_bandas.png'));

%% (d) Umbralado suave de Donoho-Johnstone vs filtro lineal
[v,fv] = audioread(fullfile(dat,'voz.wav')); v = v(:,1);
if fv ~= FS, v = resample(v,FS,fv); end
v = v(1:min(end,10*FS)); v = v/max(abs(v))*0.5;
SNRin = 10; sn = sqrt(mean(v.^2)/10^(SNRin/10)); y0 = v + sn*randn(size(v));
snr = @(ref,y) 10*log10(sum(ref.^2)/sum((ref-y).^2));
yh = denoise_wav(y0,J,'haar',1); yd = denoise_wav(y0,J,'db2',1);
mejor = -inf; for fc = 1000:250:7500
    [bb,aa] = butter(4,fc/(FS/2)); s = snr(v,filter(bb,aa,y0)); if s > mejor, mejor = s; fcb = fc; yl = filter(bb,aa,y0); end
end
fprintf('\nPROBLEMA 13(d): voz.wav + ruido blanco, SNR de entrada %.1f dB, umbral universal, tramas de %d con solapamiento 50 %% (Hann)\n', snr(v,y0), N);
fprintf('  Haar + umbral suave : SNR %.2f dB\n', snr(v,yh));
fprintf('  db2  + umbral suave : SNR %.2f dB\n', snr(v,yd));
fprintf('  pasa-bajos Butterworth 4 (mejor fc = %d Hz) : SNR %.2f dB\n', fcb, snr(v,yl));
nm = @(y) y/max(1,max(abs(y)));
audiowrite(fullfile(out,'voz_limpia.wav'),nm(v),FS);   audiowrite(fullfile(out,'voz_ruidosa.wav'),nm(y0),FS);
audiowrite(fullfile(out,'voz_db2.wav'),nm(yd),FS);     audiowrite(fullfile(out,'voz_pasabajos.wav'),nm(yl),FS);
figure('Position',[100 100 700 420]);
[P0,fr] = pwelch(v,1024,512,1024,FS); P1 = pwelch(y0,1024,512,1024,FS); P2 = pwelch(yd,1024,512,1024,FS); P3 = pwelch(yl,1024,512,1024,FS);
plot(fr,10*log10([P0 P1 P2 P3])); grid on; legend('limpia','ruidosa','db2 Donoho','pasa-bajos'); xlabel('f (Hz)'); ylabel('dB/Hz'); title('Eliminacion de ruido');
print('-dpng','-r150',fullfile(out,'p13_denoise.png'));

%% (e) Compresor wavelet: tasa-distorsion frente a ADPCM
senales = {'voz.wav','musica.wav'}; figure('Position',[100 100 900 380]);
for q = 1:2
    [s,fs0] = audioread(fullfile(dat,senales{q})); s = s(:,1);
    if fs0 ~= FS, s = resample(s,FS,fs0); end
    s = s(1:min(end,10*FS)); s = s/max(abs(s))*0.9;
    fprintf('\nPROBLEMA 13(e): %s\n  %-6s %10s %10s %10s\n', senales{q}, 'coder','paso','kbps','SNR dB');
    subplot(1,2,q); hold on; grid on;
    for t = {'haar','db2'}
        tipo = t{1}; D = logspace(-3.6,-1.2,10); R = zeros(size(D)); S = R;
        for i = 1:numel(D), [R(i),S(i)] = rd_dwt(s,FS,tipo,D(i)); fprintf('  %-6s %10.4f %10.1f %10.2f\n', tipo, D(i), R(i)/1000, S(i)); end
        plot(R/FS,S,'-o','DisplayName',['wavelet ' tipo]);
    end
    s5 = s(1:min(end,5*FS)); xi = round(s5*32767);
    by = ima_adpcm_enc(xi,256); ya = ima_adpcm_dec(by,256); n = numel(ya);
    Ra = numel(by)*8/(n/FS); Sa = snr(xi(1:n),ya);
    fprintf('  ADPCM  %10s %10.1f %10.2f\n', '-', Ra/1000, Sa);
    plot(Ra/FS,Sa,'ks','MarkerSize',10,'MarkerFaceColor','k','DisplayName','IMA ADPCM');
    if q == 2     % MP3 propio de la Parte I (problema6, musica.wav a 44.1 kHz): kbps y SNR medidos
        kb = [64 96 128 192]; sm = [16.64 24.72 29.83 37.40];
        fprintf('  MP3 (Parte I, 44.1 kHz, ancho completo): ');
        for i = 1:4, fprintf('%d kbps = %.2f bits/muestra -> %.2f dB | ', kb(i), kb(i)*1000/44100, sm(i)); end
        fprintf('\n');
        plot(kb*1000/44100,sm,'-^','Color',[0.85 0.33 0.1],'DisplayName','MP3 propio (44.1 kHz)');
    end
    xlabel('bits por muestra'); ylabel('SNR (dB)'); title(senales{q}); legend('Location','southeast');
end
print('-dpng','-r150',fullfile(out,'p13_rd.png'));
diary off;

%% ---------- funciones locales ----------
function [s,d] = paso_f(x,tipo)         % un nivel de analisis por lifting (extension periodica), ortonormal
    se = x(1:2:end); do = x(2:2:end);
    if strcmp(tipo,'haar')
        d = do - se; s = se + d/2; s = s*sqrt(2); d = d/sqrt(2);
    else
        r3 = sqrt(3);
        s = se + r3*do;
        d = do - (r3/4)*s - ((r3-2)/4)*circshift(s,1);
        s = s - circshift(d,-1);
        s = s*(r3-1)/sqrt(2); d = d*(r3+1)/sqrt(2);
    end
end
function x = ipaso_f(s,d,tipo)
    if strcmp(tipo,'haar')
        s = s/sqrt(2); d = d*sqrt(2); se = s - d/2; do = d + se;
    else
        r3 = sqrt(3);
        s = s*sqrt(2)/(r3-1); d = d*sqrt(2)/(r3+1);
        s = s + circshift(d,-1);
        d = d + (r3/4)*s + ((r3-2)/4)*circshift(s,1);
        se = s - r3*d; do = d;
    end
    x = zeros(2*numel(se),1); x(1:2:end) = se; x(2:2:end) = do;
end
function c = dwt_f(x,J,tipo)             % salida [aJ dJ ... d1]
    c = x(:); n = numel(c);
    for j = 1:J, [s,d] = paso_f(c(1:n),tipo); c(1:n) = [s; d]; n = n/2; end
end
function x = idwt_f(c,J,tipo)
    x = c(:); N = numel(x);
    for j = J:-1:1, n = N/2^(j-1); m = n/2; x(1:n) = ipaso_f(x(1:m),x(m+1:n),tipo); end
end
function y = denoise_wav(x,J,tipo,esc)   % umbral suave universal, tramas de 1024, Hann 50 % y suma
    N = 1024; H = N/2; w = 0.5 - 0.5*cos(2*pi*(0:N-1)'/N); x = x(:); L = numel(x);
    nfr = ceil(L/H) + 1; P = (nfr+1)*H; xp = [zeros(H,1); x; zeros(P-H-L,1)]; y = zeros(P,1);
    for k = 1:nfr
        ii = (k-1)*H + (1:N); c = dwt_f(xp(ii).*w,J,tipo);
        sig = median(abs(c(N/2+1:N)))/0.6745; lam = esc*sig*sqrt(2*log(N));
        det = c(N/2^J+1:N); c(N/2^J+1:N) = sign(det).*max(abs(det)-lam,0);
        y(ii) = y(ii) + idwt_f(c,J,tipo);
    end
    y = y(H+(1:L));
end
function [R,S] = rd_dwt(x,FS,tipo,Delta)  % umbral muerto + paso uniforme + entropia de orden cero por banda
    N = 1024; J = 5; nf = floor(numel(x)/N); X = reshape(x(1:nf*N),N,nf); C = zeros(N,nf);
    for k = 1:nf, C(:,k) = dwt_f(X(:,k),J,tipo); end
    Q = sign(C).*floor(abs(C)/Delta + 0.3);          % ceros si |c| < 0.7 Delta
    idx = {1:32, 33:64, 65:128, 129:256, 257:512, 513:1024}; bits = 0;
    for b = 1:6
        q = Q(idx{b},:); q = q(:); [~,~,ic] = unique(q); p = accumarray(ic,1)/numel(q);
        bits = bits - numel(q)*sum(p.*log2(p));
    end
    Y = zeros(N,nf); for k = 1:nf, Y(:,k) = idwt_f(Q(:,k)*Delta,J,tipo); end
    xr = X(:); yr = Y(:); R = bits/(nf*N/FS); S = 10*log10(sum(xr.^2)/sum((xr-yr).^2));
end
