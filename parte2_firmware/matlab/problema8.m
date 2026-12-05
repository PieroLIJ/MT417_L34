%% PROBLEMA 8: Filtros de audio fundamentales y realizacion en punto flotante
% Incisos que resuelve este script:
%   (a) seis filtros IIR por transformacion bilineal con predistorsion: H(z), respuesta y ecuacion en diferencias
%   (c) low-shelf de f0 = 200 Hz con fs = 16 kHz y 44.1 kHz: radio de polos y efecto de redondear a precision simple
%   (d) FIR de orden 64 (Hamming, fc = 4 kHz, fs = 16 kHz) y biquad Butterworth: modulo, fase, retardo de grupo,
%       y exportacion de coeficientes a una cabecera de C (src/coef_filtros.h) para el ESP32.
% Los incisos (b) y (e) se responden en el informe y con el firmware (benchmark en el ESP32).
% No usa toolboxes: todo es MATLAB base.
clear; close all; clc;

fs     = 16000;
dirOut = fullfile(fileparts(mfilename('fullpath')), '..', '..', 'datos', 'resultados', 'p8');
dirFw  = fullfile(fileparts(mfilename('fullpath')), '..', 'parte2', 'src');
if ~exist(dirOut, 'dir'), mkdir(dirOut); end
fid = fopen(fullfile(dirOut, 'p8_ecuaciones.txt'), 'w');

%% (a) Seis filtros por bilineal con predistorsion de frecuencia
% Prototipo analogico NORMALIZADO (w0 = 1 rad/s), como polinomios en s: [coef s^2, s^1, s^0].
% Bilineal con predistorsion: s = K (1 - z^-1)/(1 + z^-1), K = 1/tan(pi f0/fs).
% Con ese K la frecuencia analogica 1 rad/s (f0) cae EXACTAMENTE en f0 digital; sin predistorsion
% (K = fs/(2 pi f0)) la frecuencia se comprimiria: w_a = 2 fs tan(w_d/2) (alabeo).
Rp = 1;                                           % rizado Chebyshev (dB)
eps_ = sqrt(10^(Rp/10) - 1);
ac = asinh(1/eps_)/2;
sg = sinh(ac)*sin(pi/4);   Om = cosh(ac)*cos(pi/4);   rho = sg^2 + Om^2;   % polos Chebyshev orden 2
A6 = 10^(6/40);                                   % ganancia +6 dB para peaking y shelving

F(1).nombre = 'Paso-bajo Butterworth 2do orden, fc = 2 kHz';
F(1).f0 = 2000;  F(1).bs = [0 0 1];            F(1).as = [1 sqrt(2) 1];
F(2).nombre = 'Paso-alto Chebyshev I 2do orden, 1 dB, fc = 300 Hz';
F(2).f0 = 300;   F(2).bs = [1/sqrt(1+eps_^2) 0 0];  F(2).as = [1 2*sg/rho 1/rho];
F(3).nombre = 'Paso-banda, f0 = 1 kHz, Q = 2';
F(3).f0 = 1000;  F(3).bs = [0 1/2 0];          F(3).as = [1 1/2 1];
F(4).nombre = 'Notch (ranura), f0 = 60 Hz, Q = 30';
F(4).f0 = 60;    F(4).bs = [1 0 1];            F(4).as = [1 1/30 1];
F(5).nombre = 'Peaking EQ, f0 = 1 kHz, +6 dB, Q = 1';
F(5).f0 = 1000;  F(5).bs = [1 A6 1];           F(5).as = [1 1/A6 1];
F(6).nombre = 'Low-shelf, f0 = 200 Hz, +6 dB, Q = 1/sqrt(2)';
F(6).f0 = 200;   F(6).bs = A6*[1 sqrt(A6)*sqrt(2) A6];   F(6).as = [A6 sqrt(A6)*sqrt(2) 1];

fgrid = logspace(log10(10), log10(fs/2*0.999), 800);
wgrid = 2*pi*fgrid/fs;
figure('Color', 'w', 'Position', [60 60 1100 650]);
tl = tiledlayout(2, 3, 'TileSpacing', 'compact');
title(tl, sprintf('Problema 8(a): filtros por bilineal con predistorsion (fs = %d Hz)', fs));
pf2(fid, 'PROBLEMA 8(a): filtros IIR de segundo orden, fs = %d Hz\n', fs);
pf2(fid, 'Forma: H(z) = (b0 + b1 z^-1 + b2 z^-2) / (1 + a1 z^-1 + a2 z^-2)\n');
pf2(fid, 'Ecuacion en diferencias: y[n] = b0 x[n] + b1 x[n-1] + b2 x[n-2] - a1 y[n-1] - a2 y[n-2]\n\n');
for k = 1:numel(F)
    [b, a] = bilineal(F(k).bs, F(k).as, F(k).f0, fs);
    F(k).b = b;  F(k).a = a;
    pf2(fid, '--- %d) %s ---\n', k, F(k).nombre);
    pf2(fid, 'b = [%.8f  %.8f  %.8f]\n', b);
    pf2(fid, 'a = [1  %.8f  %.8f]\n', a(2), a(3));
    pf2(fid, 'y[n] = %.6f x[n] %+.6f x[n-1] %+.6f x[n-2] %+.6f y[n-1] %+.6f y[n-2]\n\n', b(1), b(2), b(3), -a(2), -a(3));
    nexttile;
    semilogx(fgrid, 20*log10(abs(resp(b, a, wgrid)) + 1e-12), 'LineWidth', 1.4); hold on; grid on;
    xline(F(k).f0, '--');
    title(F(k).nombre, 'FontSize', 9); xlabel('f (Hz)'); ylabel('|H| (dB)');
    xlim([10 fs/2]);
end
exportgraphics(gcf, fullfile(dirOut, 'p8a_filtros.png'), 'Resolution', 200);

% Efecto de la predistorsion (ejemplo con el paso-bajo de 2 kHz): con y sin K corregido
Ksin = fs/(2*pi*F(1).f0);                           % K de la bilineal sin predistorsion (w_d ~ w_a)
[bn, an] = bilineal_K(F(1).bs, F(1).as, Ksin);
[bp, ap] = bilineal(F(1).bs, F(1).as, F(1).f0, fs);
pf2(fid, '\nPredistorsion (paso-bajo de 2 kHz, |H| en fc):\n');
pf2(fid, '  con predistorsion: %.2f dB (debe ser -3.01 dB)\n', 20*log10(abs(resp(bp, ap, 2*pi*F(1).f0/fs))));
pf2(fid, '  sin predistorsion: %.2f dB\n\n', 20*log10(abs(resp(bn, an, 2*pi*F(1).f0/fs))));

%% (c) Low-shelf de 200 Hz: radio de los polos y redondeo a precision simple
pf2(fid, 'PROBLEMA 8(c): low-shelf f0 = 200 Hz, +6 dB, Q = 1/sqrt(2)\n');
pf2(fid, '%8s  %12s  %12s  %14s  %14s  %12s\n', 'fs (Hz)', 'radio (dbl)', '1 - radio', 'radio (single)', 'desv. max (dB)', 'en f (Hz)');
fsl = [16000 44100];
figure('Color', 'w', 'Position', [100 100 900 420]); hold on; grid on;
col = lines(numel(fsl));
res = zeros(numel(fsl), 5);
for j = 1:numel(fsl)
    fsj = fsl(j);
    [b, a] = bilineal(F(6).bs, F(6).as, 200, fsj);
    bs_ = double(single(b));  as_ = double(single(a));
    rd = max(abs(roots(a)));  rs = max(abs(roots(as_)));
    fg = logspace(log10(5), log10(fsj/2*0.999), 3000);   wg = 2*pi*fg/fsj;
    dev = 20*log10(abs(resp(bs_, as_, wg))) - 20*log10(abs(resp(b, a, wg)));
    [dmax, im] = max(abs(dev));
    res(j, :) = [fsj rd 1-rd rs dmax];
    pf2(fid, '%8d  %12.9f  %12.3e  %14.9f  %14.3e  %12.1f\n', fsj, rd, 1-rd, rs, dmax, fg(im));
    semilogx(fg, dev, 'LineWidth', 1.2, 'Color', col(j, :), 'DisplayName', sprintf('fs = %d Hz', fsj));
end
xlabel('Frecuencia (Hz)'); ylabel('Desviacion de |H| por redondeo (dB)');
title('Low-shelf de 200 Hz: coeficientes en precision simple frente a doble');
legend('Location', 'best'); set(gca, 'XScale', 'log');
exportgraphics(gcf, fullfile(dirOut, 'p8c_shelf_single.png'), 'Resolution', 200);
pf2(fid, '\nAl subir fs con f0 fijo, w0 = 2 pi f0/fs -> 0: los polos se pegan a z = 1 (radio -> 1, a1 -> -2, a2 -> 1).\n');
pf2(fid, 'Una variacion de 1e-7 en a1 o a2 (error del redondeo) mueve mas los polos y la respuesta cerca de f0.\n\n');

%% (d) FIR de orden 64 (65 coeficientes, Hamming, fc = 4 kHz) y biquad Butterworth de 2do orden
fc = 4000;  M = 64;  n = 0:M;
sinc_ = @(x) sin(pi*x + (x == 0)*eps) ./ (pi*x + (x == 0)*eps);
h = (2*fc/fs) * sinc_(2*fc/fs*(n - M/2));
h = h .* (0.54 - 0.46*cos(2*pi*n/M));
h(abs(h) < 1e-12) = 0;                               % ceros exactos de la sinc (media banda)
h = h / sum(h);                                      % ganancia 1 en continua
[bq, aq] = bilineal(F(1).bs, F(1).as, fc, fs);       % Butterworth de 2do orden con fc = 4 kHz

fl = linspace(1, fs/2*0.999, 4000);   wl = 2*pi*fl/fs;
Hf = resp(h, 1, wl);   Hb = resp(bq, aq, wl);
gdf = -diff(unwrap(angle(Hf))) ./ diff(wl);
gdb = -diff(unwrap(angle(Hb))) ./ diff(wl);
figure('Color', 'w', 'Position', [140 80 900 720]);
subplot(3, 1, 1);
plot(fl, 20*log10(abs(Hf) + 1e-12), fl, 20*log10(abs(Hb)), 'LineWidth', 1.3); grid on; ylim([-80 5]);
ylabel('|H| (dB)'); legend('FIR N=64 Hamming', 'Biquad Butterworth', 'Location', 'southwest');
title('Problema 8(d): FIR y biquad con fc = 4 kHz, fs = 16 kHz');
subplot(3, 1, 2);
plot(fl, unwrap(angle(Hf)), fl, unwrap(angle(Hb)), 'LineWidth', 1.3); grid on; ylabel('Fase (rad)');
subplot(3, 1, 3);
plot(fl(1:end-1), gdf, fl(1:end-1), gdb, 'LineWidth', 1.3); grid on;
ylabel('Retardo de grupo (muestras)'); xlabel('Frecuencia (Hz)'); ylim([0 40]);
exportgraphics(gcf, fullfile(dirOut, 'p8d_fir_vs_biquad.png'), 'Resolution', 200);
pf2(fid, 'PROBLEMA 8(d): FIR 65 coeficientes (retardo de grupo = %g muestras = %.2f ms) y biquad (retardo en DC = %.2f muestras)\n', ...
    M/2, 1000*M/2/fs, gdb(1));
pf2(fid, 'Biquad Butterworth fc = 4 kHz: b = [%.8f %.8f %.8f], a = [1 %.8f %.8f]\n', bq, aq(2), aq(3));
pf2(fid, 'Atenuacion en 4 kHz: FIR %.2f dB, biquad %.2f dB\n', 20*log10(abs(resp(h, 1, 2*pi*fc/fs))), 20*log10(abs(resp(bq, aq, 2*pi*fc/fs))));

%% Exportacion a cabecera de C (precision simple, orden de esp-dsp: [b0 b1 b2 a1 a2])
fh = fopen(fullfile(dirFw, 'coef_filtros.h'), 'w');
fprintf(fh, '/* Generado por problema8.m (no editar a mano). fs = %d Hz, precision simple. */\n', fs);
fprintf(fh, '#ifndef COEF_FILTROS_H\n#define COEF_FILTROS_H\n\n');
fprintf(fh, '/* FIR paso-bajo, orden 64 (65 coeficientes), Hamming, fc = 4 kHz. Simetrico (fase lineal). */\n');
fprintf(fh, '#define FIR_N %d\n', numel(h));
fprintf(fh, 'static const float FIR_H[FIR_N] = {\n');
for i = 1:numel(h)
    fprintf(fh, '    %s,', cnum(h(i)));
    if mod(i, 4) == 0, fprintf(fh, '\n'); end
end
fprintf(fh, '\n};\n\n');
fprintf(fh, '/* Biquad paso-bajo Butterworth de 2do orden, fc = 4 kHz: {b0, b1, b2, a1, a2}. */\n');
fprintf(fh, '/* Denominador 1 + a1 z^-1 + a2 z^-2 (convencion de MATLAB y de dsps_biquad_f32). */\n');
cb = [bq aq(2) aq(3)];  cb(abs(cb) < 1e-12) = 0;
fprintf(fh, 'static const float BQ_LP[5] = { %s, %s, %s, %s, %s };\n\n', cnum(cb(1)), cnum(cb(2)), cnum(cb(3)), cnum(cb(4)), cnum(cb(5)));
fprintf(fh, '#endif\n');
fclose(fh);
pf2(fid, '\nCabecera escrita en parte2_firmware/parte2/src/coef_filtros.h\n');
fclose(fid);
save(fullfile(dirOut, 'p8_coeficientes.mat'), 'F', 'h', 'bq', 'aq', 'res');

%% ----------------------------- funciones locales -----------------------------
function s = cnum(x)
% Numero como literal float de C valido (precision simple): 0 -> '0.0f', 0.5 -> '0.5f'.
s = sprintf('%.9g', double(single(x)));
if isempty(regexp(s, '[.eE]', 'once')), s = [s '.0']; end
s = [s 'f'];
end

function pf2(fid, varargin)
% Imprime en la consola y en el archivo de texto.
fprintf(1, varargin{:});
fprintf(fid, varargin{:});
end

function [b, a] = bilineal(bs, as, f0, fs)
% Bilineal con predistorsion: s = K (1 - z^-1)/(1 + z^-1), K = 1/tan(pi f0/fs), prototipo con w0 = 1.
K = 1/tan(pi*f0/fs);
[b, a] = bilineal_K(bs, as, K);
end

function [b, a] = bilineal_K(bs, as, K)
% bs, as = [c2 c1 c0] (potencias s^2, s^1, s^0). Devuelve b, a con a(1) = 1.
nz = @(p) [p(1)*K^2 + p(2)*K + p(3), -2*p(1)*K^2 + 2*p(3), p(1)*K^2 - p(2)*K + p(3)];
b = nz(bs);  a = nz(as);
b = b / a(1);  a = a / a(1);
end

function H = resp(b, a, w)
% Respuesta en frecuencia en w (rad/muestra) de H(z) = B(z^-1)/A(z^-1).
zi = exp(-1j*w);
H = polyval(fliplr(b), zi) ./ polyval(fliplr(a), zi);
end
