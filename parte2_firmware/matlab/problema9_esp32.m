% Problema 9(d): respuesta en frecuencia del ecualizador del ESP32 con ruido blanco, H = Sxy/Sxx (Welch propio).
% Requiere el firmware con el comando EQN. Cerrar el monitor de PlatformIO antes.
clear; close all; clc;
puerto = "COM3";
raiz = fileparts(fileparts(fileparts(mfilename('fullpath'))));
out  = fullfile(raiz,'datos','resultados','p9'); if ~exist(out,'dir'), mkdir(out); end
cfg = {[12 0 0],'refuerzo de graves (+12 dB)'; [0 -12 0],'recorte de medios (-12 dB)'; [0 0 12],'realce de agudos (+12 dB)'};

s = serialport(puerto, 921600, "Timeout", 10);
try, setDTR(s,false); setRTS(s,false); catch, end
pause(2.5); flush(s);

fig = figure('Position',[100 100 1000 800]);
for c = 1:size(cfg,1)
    g = cfg{c,1}; flush(s);
    writeline(s, sprintf("EQN %g %g %g", g));
    mag = uint8('MT419'); ult = zeros(1,5,'uint8'); t0 = tic;
    while toc(t0) < 20
        ult = [ult(2:end) read(s,1,"uint8")];
        if isequal(ult,mag), break; end
    end
    if ~isequal(ult,mag), clear s; error('No llego la cabecera MT419'); end
    fs = double(read(s,1,"uint32")); N = double(read(s,1,"uint32")); blk = double(read(s,1,"uint32"));
    pre = double(read(s,1,"single"));
    d = reshape(double(read(s,N/blk*2*blk,"single")), blk, 2, N/blk);
    x = reshape(d(:,1,:),[],1); y = reshape(d(:,2,:),[],1);

    % Referencia en MATLAB con los mismos coeficientes
    fa = fagudos(fs); Q = 0.707; yr = pre*x;
    [b1,a1] = rbj('low',fs,200,Q,g(1)); [b2,a2] = rbj('peak',fs,1000,Q,g(2)); [b3,a3] = rbj('high',fs,fa,Q,g(3));
    yr = filter(b3,a3,filter(b2,a2,filter(b1,a1,yr)));
    fprintf('%-30s pre = %.2f dB   error max ESP32 vs MATLAB = %.2e\n', cfg{c,2}, 20*log10(pre), max(abs(y-yr)));

    % H = Sxy/Sxx (Welch, Hann 1024, 50 %)
    L = 1024; w = 0.5-0.5*cos(2*pi*(0:L-1)'/L); Sxx = 0; Sxy = 0; nseg = 0;
    for i0 = 1:L/2:N-L+1
        X = fft(w.*x(i0:i0+L-1)); Y = fft(w.*y(i0:i0+L-1));
        Sxx = Sxx + abs(X).^2; Sxy = Sxy + conj(X).*Y; nseg = nseg+1;
    end
    H = Sxy./Sxx; fH = (0:L/2)'*fs/L; H = H(1:L/2+1);
    Ht = pre*secresp('low',fs,200,Q,g(1),fH).*secresp('peak',fs,1000,Q,g(2),fH).*secresp('high',fs,fa,Q,g(3),fH);
    ib = fH >= 50 & fH <= 7500;
    fprintf('   desviacion max medida - teorica (50 Hz..7.5 kHz) = %.3f dB\n', max(abs(20*log10(abs(H(ib)))-20*log10(abs(Ht(ib))))));
    subplot(3,1,c); semilogx(fH(2:end),20*log10(abs(H(2:end))),'b'); hold on;
    semilogx(fH(2:end),20*log10(abs(Ht(2:end))),'r--'); grid on; xlim([50 fs/2]); ylim([-20 15]);
    xlabel('f (Hz)'); ylabel('|H| (dB)'); title(cfg{c,2}); legend('medida (ESP32)','teorica','Location','southwest');
    pause(1);
end
clear s;
saveas(fig, fullfile(out,'p9_medida_esp32.png'));

function fa = fagudos(fs), fa = (fs >= 32000)*8000 + (fs < 32000)*fs/4; end
function H = secresp(tipo,fs,f0,Q,dB,f), [b,a] = rbj(tipo,fs,f0,Q,dB); z1 = exp(-1j*2*pi*f/fs); H = (b(1)+b(2)*z1+b(3)*z1.^2)./(a(1)+a(2)*z1+a(3)*z1.^2); end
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
