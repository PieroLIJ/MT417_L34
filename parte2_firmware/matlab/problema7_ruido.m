%% PROBLEMA 7(b) y 7(d): ruido propio del INMP441 y filtro paso-alto de DC
% Antes de ejecutar:
%   1) Suba al ESP32 el programa nuevo (parte2_firmware/parte2) y CIERRE el monitor serie.
%   2) Ponga el cuarto en silencio y el altavoz lejos (o sin 5 V en el MAX98357A).
% Resultados en datos/resultados/p7/
clear; close all; clc;

puerto = 'COM3';          % <-- cambie al puerto de su ESP32 (ver Administrador de dispositivos)
seg    = 10;              % segundos de silencio (la guia pide 10 s)

% Datos de la hoja del INMP441 (VERIFICAR contra su copia de la hoja de datos, inciso 7a)
sens_dBFS = -26;          % sensibilidad: -26 dBFS a 94 dB SPL (1 kHz)
SNR_hoja  = 61;           % SNR de la hoja, dBA
spl_ref   = 94;           % nivel de referencia, dB SPL

dirOut = fullfile(fileparts(mfilename('fullpath')), '..', '..', 'datos', 'resultados', 'p7');
if ~exist(dirOut, 'dir'), mkdir(dirOut); end

s = p7_abrir(puerto);
input('Silencio total. Presione Enter para capturar...', 's');
[x, fs] = p7_capturar(s, seg);
clear s;                                   % cierra el puerto

dc = mean(x);
x  = x - dc;                               % para Welch se quita la media
fprintf('Componente continua del micro: %.5f de la escala completa (%.1f dBFS)\n', dc, 20*log10(abs(dc)+eps));

%% Welch propio (ventana Hann, 50 %% de solape)
nfft = 4096;  hop = nfft/2;
w    = 0.5 - 0.5*cos(2*pi*(0:nfft-1)'/nfft);
K    = floor((numel(x) - nfft)/hop) + 1;
P    = zeros(nfft/2+1, 1);
for k = 1:K
    seg_k = x((k-1)*hop + (1:nfft)) .* w;
    X = fft(seg_k);
    P = P + abs(X(1:nfft/2+1)).^2;
end
P = P / (K * fs * sum(w.^2));
P(2:end-1) = 2*P(2:end-1);                 % densidad unilateral [(escala completa)^2/Hz]
f  = (0:nfft/2)' * fs / nfft;
df = fs / nfft;

%% Ponderacion A (IEC 61672) y banda de integracion
fA = f; fA(1) = 1;
RA = 12194^2 * fA.^4 ./ ((fA.^2 + 20.6^2) .* sqrt((fA.^2 + 107.7^2) .* (fA.^2 + 737.9^2)) .* (fA.^2 + 12194^2));
A_dB = 20*log10(RA) + 2.00;
banda = f >= 20 & f <= 0.98*fs/2;          % 20 Hz hasta casi Nyquist

pot_lin = sum(P(banda)) * df;                       % potencia sin ponderar
pot_A   = sum(P(banda) .* 10.^(A_dB(banda)/10)) * df;
% dBFS de senoidal equivalente: 0 dBFS = senoidal de pico = escala completa (potencia 1/2)
ruido_dBFS  = 10*log10(pot_lin / 0.5);
ruido_dBFSA = 10*log10(pot_A   / 0.5);
SNR_A  = (sens_dBFS) - ruido_dBFSA;        % senal de 94 dB SPL = sens_dBFS
EIN_A  = spl_ref - SNR_A;                  % ruido equivalente de entrada, dB SPL(A)

fprintf('\n--- Resultados (banda 20 Hz a %.1f kHz) ---\n', 0.98*fs/2/1000);
fprintf('Ruido sin ponderar : %6.1f dBFS\n', ruido_dBFS);
fprintf('Ruido ponderado A  : %6.1f dBFS(A)\n', ruido_dBFSA);
fprintf('SNR medida         : %6.1f dBA   (hoja de datos: %d dBA)\n', SNR_A, SNR_hoja);
fprintf('EIN                : %6.1f dB SPL(A)\n', EIN_A);
fprintf('Nota: la hoja integra hasta 20 kHz; aqui solo hasta %.1f kHz por fs = %d Hz,\n', 0.98*fs/2/1000, fs);
fprintf('      y el ruido acustico del cuarto se suma al del micro.\n');

%% Figuras
figure('Color','w','Position',[100 100 900 650]);
subplot(2,1,1);
semilogx(f(2:end), 10*log10(P(2:end)/0.5), 'LineWidth', 1);  grid on;
xlabel('Frecuencia (Hz)'); ylabel('DEP (dBFS/Hz)');
title(sprintf('Ruido en silencio, Welch (Hann, N=%d, 50%% solape) - SNR = %.1f dBA', nfft, SNR_A));
xlim([20 fs/2]);

% Respuesta del paso-alto de DC (7b)
fc = 20;  R = 1 - 2*pi*fc/fs;
ff = logspace(0, log10(fs/2), 400);
H  = (1 - exp(-1j*2*pi*ff/fs)) ./ (1 - R*exp(-1j*2*pi*ff/fs));
subplot(2,1,2);
semilogx(ff, 20*log10(abs(H)), 'LineWidth', 1.2); grid on; hold on;
xline(fc, '--'); xlabel('Frecuencia (Hz)'); ylabel('|H| (dB)'); ylim([-40 3]);
title(sprintf('Paso-alto de DC de primer orden: R = %.5f, fc = %d Hz', R, fc));

exportgraphics(gcf, fullfile(dirOut, 'p7_ruido.png'), 'Resolution', 200);
save(fullfile(dirOut, 'p7_ruido.mat'), 'f', 'P', 'fs', 'ruido_dBFS', 'ruido_dBFSA', 'SNR_A', 'EIN_A', 'dc');
