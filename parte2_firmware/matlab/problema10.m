% Problema 10 (b) y (d, parte MATLAB): ganancia de prediccion y desempeno de IMA ADPCM sobre las senales de prueba.
% Salidas en datos/resultados/p10 (consola, figura y los WAV decodificados para escuchar).
clear; close all; clc;
raiz = fileparts(fileparts(fileparts(mfilename('fullpath'))));
dat  = fullfile(raiz,'datos'); out = fullfile(dat,'resultados','p10'); if ~exist(out,'dir'), mkdir(out); end
diary(fullfile(out,'p10_consola.txt'));
archivos = {'musica.wav','transitorios.wav','tono.wav','voz.wav'};
TMAX = 10;                                         % s por senal (el bucle de MATLAB es lento)

%% (c) Razon de compresion exacta
nBlock = 256; spb = (nBlock-4)*2 + 1;
fprintf('PROBLEMA 10(c): bloque de %d bytes = 4 de cabecera + %d de codigos -> %d muestras por bloque\n', nBlock, nBlock-4, spb);
fprintf(' PCM 16 bits: %d bytes por bloque -> razon %.4f : 1, %.4f bits por muestra\n', 2*spb, 2*spb/nBlock, 8*nBlock/spb);

%% (b) y (d)
fprintf('\nPROBLEMA 10(b)/(d)\n %-18s %6s %10s %12s %10s %12s %10s\n','senal','fs','rho1','Gp opt (dB)','Gp IMA (dB)','SNR (dB)','SNRseg');
R = zeros(0,6);
for k = 1:numel(archivos)
    f = fullfile(dat,archivos{k}); if ~exist(f,'file'), continue; end
    [x,fs] = audioread(f); x = x(:,1); x = x(1:min(end,round(TMAX*fs)));
    xi = round(x*32767);
    xm = xi - mean(xi);
    rho = sum(xm(1:end-1).*xm(2:end))/sum(xm.^2);
    Gopt = -10*log10(1-rho^2); Gima = -10*log10(2*(1-rho));          % 1/(1-rho^2) y 1/(2(1-rho))
    by = ima_adpcm_enc(xi,nBlock); y = ima_adpcm_dec(by,nBlock);
    n = numel(y); e = xi(1:n)-y;
    snr = 10*log10(sum(double(xi(1:n)).^2)/sum(e.^2));
    L = round(0.02*fs); nf = floor(n/L); ss = zeros(nf,1); ok = false(nf,1);
    for i = 1:nf
        s_ = xi((i-1)*L+(1:L)); e_ = e((i-1)*L+(1:L));
        if sum(s_.^2) > 0 && sum(e_.^2) > 0
            ss(i) = min(max(10*log10(sum(s_.^2)/sum(e_.^2)),-10),35); ok(i) = true;
        end
    end
    snrseg = mean(ss(ok));
    fprintf(' %-18s %6d %10.4f %12.2f %10.2f %12.2f %10.2f\n', archivos{k}, fs, rho, Gopt, Gima, snr, snrseg);
    audiowrite(fullfile(out,['adpcm_' archivos{k}]), y/32768, fs);
    R(end+1,:) = [rho Gopt Gima snr snrseg fs]; %#ok<SAGROW>
end
fprintf('\n El predictor fijo a = 1 de IMA ADPCM da ganancia (Gp > 1) solo si 2(1 - rho1) < 1, es decir rho1 > 0.5.\n');

r = linspace(-0.2,0.995,500);
fig = figure('Position',[100 100 800 450]); hold on; grid on;
plot(r,-10*log10(1-r.^2),'b','LineWidth',1.5); plot(r,-10*log10(2*(1-r)),'r','LineWidth',1.5);
if ~isempty(R), plot(R(:,1),R(:,3),'ko','MarkerFaceColor','k'); end
yline(0,'k:'); ylim([-5 25]); xlabel('\rho_1'); ylabel('G_p (dB)');
legend('a = \rho_1 (optimo)','a = 1 (IMA ADPCM)','senales de prueba','Location','northwest');
title('Ganancia de prediccion de primer orden'); saveas(fig, fullfile(out,'p10_ganancia_prediccion.png'));
save(fullfile(out,'p10_resultados.mat'),'R','archivos');
diary off;
