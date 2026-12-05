% Problema 9 (a), (b), (c) y curvas teoricas de (d): ecualizador de tres bandas (Bristow-Johnson).
% Solo MATLAB base. Salidas en datos/resultados/p9.
clear; close all; clc;
raiz = fileparts(fileparts(fileparts(mfilename('fullpath'))));
out  = fullfile(raiz,'datos','resultados','p9'); if ~exist(out,'dir'), mkdir(out); end
diary(fullfile(out,'p9_consola.txt')); 
Q  = 0.707;
f0 = [200 1000 NaN];                      % graves, medios, agudos (agudos depende de fs)
f  = logspace(log10(20),log10(20000),2000);

%% (a) Ganancia real de la cascada en cada f0 (las colas de las otras secciones suman)
fprintf('PROBLEMA 9(a): ganancia configurada frente a ganancia real de la cascada en f0\n');
for fs = [16000 44100]
    fa = fagudos(fs); fc = [200 1000 fa];
    fprintf('\n fs = %d Hz, bandas %d / %d / %d Hz, Q = %.3f\n', fs, fc(1), fc(2), fc(3), Q);
    fprintf('  %-22s %8s %12s %12s %10s\n','configuracion','f0 (Hz)','config (dB)','real (dB)','error (dB)');
    cfg = {[12 0 0],'graves +12'; [0 12 0],'medios +12'; [0 0 12],'agudos +12'; [12 12 12],'las tres +12'; [12 -12 12],'+12/-12/+12'};
    for c = 1:size(cfg,1)
        g = cfg{c,1};
        for k = 1:3
            if g(k) ~= 0
                H = eqresp(fs,g,fc(k)); real_dB = 20*log10(abs(H));
                fprintf('  %-22s %8.0f %12.2f %12.2f %10.2f\n', cfg{c,2}, fc(k), g(k), real_dB, real_dB-g(k));
            end
        end
    end
end

% Suma exacta en dB: |Htotal|_dB = suma de las tres |Hi|_dB
g = [12 -12 12]; fs = 44100; fc = [200 1000 fagudos(fs)];
H1 = secresp('low',fs,fc(1),Q,g(1),f); H2 = secresp('peak',fs,fc(2),Q,g(2),f); H3 = secresp('high',fs,fc(3),Q,g(3),f);
fprintf('\n Cascada: max | dB(H1*H2*H3) - (dB(H1)+dB(H2)+dB(H3)) | = %.2e dB\n', ...
    max(abs(20*log10(abs(H1.*H2.*H3)) - (20*log10(abs(H1))+20*log10(abs(H2))+20*log10(abs(H3))))));

% Shelving: Q = 0.707 equivale a S = 1:  alpha = sin(w0)/2 * sqrt((A+1/A)(1/S-1)+2)
A = 10^(12/40); w0 = 2*pi*200/44100; S = 1;
alS = sin(w0)/2*sqrt((A+1/A)*(1/S-1)+2); alQ = sin(w0)/(2*Q);
fprintf(' Shelving: alpha(S=1) = %.6e, alpha(Q=0.707) = %.6e, diferencia relativa %.2e (Q = 1/sqrt(2) da igualdad exacta)\n', alS, alQ, abs(alS-alQ)/alS);

%% (b) high-shelf de 8 kHz con fs = 16 kHz: w0 = pi -> sin(w0) = 0 -> alpha = 0 -> el filtro degenera
fprintf('\nPROBLEMA 9(b): high-shelf de 8 kHz con fs = 16 kHz (w0 = pi)\n');
[b,a] = rbj('high',16000,8000,Q,12);
fprintf(' alpha = sin(pi)/(2Q) = %.2e\n b = [%.6f %.6f %.6f]\n a = [%.6f %.6f %.6f]\n', sin(pi)/(2*Q), b, a);
Hn = resp(b,a,linspace(0,7990,500),16000);
fprintf(' max |H(f)|_dB con +12 dB = %.2e dB (el cero y el polo en z = -1 se cancelan: H(z) = 1)\n', max(abs(20*log10(abs(Hn)))));
fprintf(' Solucion elegida: con fs = 16 kHz los agudos se desplazan a fs/4 = 4 kHz; con fs = 44.1 kHz se usa 8 kHz.\n');

%% (c) Margen: pico de la respuesta total frente a la preatenuacion necesaria
fprintf('\nPROBLEMA 9(c): preatenuacion para no saturar (pico de |H| total)\n');
for fs = [16000 44100]
    fa = fagudos(fs); ff = logspace(log10(20),log10(0.49*fs),2000);
    fprintf(' fs = %d Hz\n  %-14s %12s\n', fs, 'ganancias', 'pico (dB)');
    for g = {[12 0 0],[0 12 0],[0 0 12],[12 12 12],[12 -12 12]}
        gg = g{1}; pk = max(20*log10(abs(eqresp(fs,gg,ff))));
        fprintf('  %-14s %12.2f   -> preatenuacion %.2f dB\n', mat2str(gg), pk, max(pk,0));
    end
end

%% (d) Curvas teoricas para tres configuraciones (graves, medios, agudos)
cf = {[12 0 0],'refuerzo de graves (+12 dB)'; [0 -12 0],'recorte de medios (-12 dB)'; [0 0 12],'realce de agudos (+12 dB)'};
fig = figure('Position',[100 100 1000 700]);
for p = 1:2
    fs = [16000 44100]; fs = fs(p); ff = logspace(log10(20),log10(fs/2*0.99),1500);
    subplot(2,1,p); hold on; grid on;
    for c = 1:3, semilogx(ff,20*log10(abs(eqresp(fs,cf{c,1},ff))),'LineWidth',1.4); end
    set(gca,'XScale','log'); xlim([20 fs/2]); ylim([-15 15]);
    xlabel('f (Hz)'); ylabel('|H| (dB)'); title(sprintf('Ecualizador teorico, fs = %d Hz (agudos en %d Hz)', fs, fagudos(fs)));
    legend(cf{:,2},'Location','southwest');
end
saveas(fig, fullfile(out,'p9_teorica.png'));
diary off;

%% ---------- funciones locales ----------
function fa = fagudos(fs), fa = (fs >= 32000)*8000 + (fs < 32000)*fs/4; end
function H = eqresp(fs,g,f)
    fa = fagudos(fs); Q = 0.707;
    H = secresp('low',fs,200,Q,g(1),f).*secresp('peak',fs,1000,Q,g(2),f).*secresp('high',fs,fa,Q,g(3),f);
end
function H = secresp(tipo,fs,f0,Q,dB,f), [b,a] = rbj(tipo,fs,f0,Q,dB); H = resp(b,a,f,fs); end
function H = resp(b,a,f,fs)
    z1 = exp(-1j*2*pi*f/fs); H = (b(1)+b(2)*z1+b(3)*z1.^2)./(a(1)+a(2)*z1+a(3)*z1.^2);
end
function [b,a] = rbj(tipo,fs,f0,Q,dB)
    A = 10^(dB/40); w0 = 2*pi*f0/fs; cs = cos(w0); sn = sin(w0); al = sn/(2*Q); sA = 2*sqrt(A)*al;
    switch tipo
        case 'low'
            b = [A*((A+1)-(A-1)*cs+sA),  2*A*((A-1)-(A+1)*cs), A*((A+1)-(A-1)*cs-sA)];
            a = [(A+1)+(A-1)*cs+sA, -2*((A-1)+(A+1)*cs), (A+1)+(A-1)*cs-sA];
        case 'peak'
            b = [1+al*A, -2*cs, 1-al*A]; a = [1+al/A, -2*cs, 1-al/A];
        case 'high'
            b = [A*((A+1)+(A-1)*cs+sA), -2*A*((A-1)+(A+1)*cs), A*((A+1)+(A-1)*cs-sA)];
            a = [(A+1)-(A-1)*cs+sA, 2*((A-1)-(A+1)*cs), (A+1)-(A-1)*cs-sA];
    end
    b = b/a(1); a = a/a(1);
end
