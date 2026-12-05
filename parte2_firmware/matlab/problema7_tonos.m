%% PROBLEMA 7(c): respuesta del micro a tonos de 100 Hz a 7 kHz
% Fuente: audifono/altavoz de referencia a distancia y volumen FIJOS (los .wav estan en datos/tonos_p7).
% Medidor de SPL: app del celular puesta en el MISMO punto donde luego va el INMP441.
% Si la app mide en dB(A) (lo normal), ponga aqui aplicarA = true: el script resta la ponderacion A
% de cada frecuencia para obtener el SPL plano (sin ponderar), que es el que corresponde a la sensibilidad.
% Con fs = 16 kHz el limite es 8 kHz (Nyquist), por eso el ultimo tono es de 7 kHz.
% Resultados en datos/resultados/p7/ (con fecha y hora, no se sobrescriben).
clear; close all; clc;

puerto    = 'COM3';
freqs     = [100 200 315 500 800 1000 1600 2500 4000 6000 7000];
seg       = 2;
aplicarA  = true;                        % true si la app del celular mide en dB(A)
sens_dBFS = -26;  spl_ref = 94;          % hoja del INMP441 (verificar)
umbral    = -78;                         % por debajo, se considera que el tono no se capto

dirOut = fullfile(fileparts(mfilename('fullpath')), '..', '..', 'datos', 'resultados', 'p7');
if ~exist(dirOut, 'dir'), mkdir(dirOut); end
marca = datestr(now, 'yyyymmdd_HHMMSS');

% Ponderacion A (IEC 61672) en dB para cada frecuencia
RA = @(f) 12194^2*f.^4 ./ ((f.^2+20.6^2).*sqrt((f.^2+107.7^2).*(f.^2+737.9^2)).*(f.^2+12194^2));
Adb = 20*log10(RA(freqs)) + 2.00;

s = p7_abrir(puerto);
nf = numel(freqs);
medido = zeros(nf,1);  spl_app = nan(nf,1);
for k = 1:nf
    ok = false;
    while ~ok
        fprintf('\n[%d/%d] Tono de %d Hz: inicie el audio y escriba el SPL anotado (o solo Enter).\n', k, nf, freqs(k));
        r = input('   SPL de la app (dB) y Enter para capturar: ', 's');
        spl_app(k) = NaN;
        if ~isempty(r), spl_app(k) = str2double(r); end
        [x, fs] = p7_capturar(s, seg);
        x = x(round(0.5*fs)+1:end);
        n = (0:numel(x)-1)';
        c = 2 * mean(x .* exp(-1j*2*pi*freqs(k)*n/fs));
        medido(k) = 20*log10(abs(c));
        fprintf('   Amplitud medida: %.1f dBFS\n', medido(k));
        if medido(k) < umbral
            fprintf('   AVISO: nivel muy bajo, el tono casi no se capto (audio detenido o muy lejos). Repita este tono.\n');
        else
            ok = true;
        end
    end
end
clear s;

if aplicarA, spl = spl_app - Adb(:); else, spl = spl_app; end   % SPL plano
esperado = sens_dBFS + (spl - spl_ref);
T = table(freqs(:), medido, spl_app, spl, esperado, medido - esperado, ...
    'VariableNames', {'f_Hz','medido_dBFS','SPL_app_dB','SPL_plano_dB','esperado_dBFS','diferencia_dB'});
disp(T);
writetable(T, fullfile(dirOut, ['p7_tonos_' marca '.csv']));

figure('Color','w','Position',[100 100 800 450]);
semilogx(freqs, medido, 'o-', 'LineWidth', 1.4); hold on; grid on;
if any(~isnan(spl)), semilogx(freqs, esperado, 's--', 'LineWidth', 1.2); end
xlabel('Frecuencia (Hz)'); ylabel('Amplitud (dBFS)');
title('INMP441: respuesta medida a tonos');
if any(~isnan(spl)), legend('Medido', 'Esperado por sensibilidad', 'Location', 'best'); end
xlim([80 8000]);
exportgraphics(gcf, fullfile(dirOut, ['p7_tonos_' marca '.png']), 'Resolution', 200);
save(fullfile(dirOut, ['p7_tonos_' marca '.mat']), 'freqs', 'medido', 'spl_app', 'spl', 'esperado', 'aplicarA');
