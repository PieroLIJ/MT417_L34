% Problema 8(e): benchmark y barrido filtrado en el ESP32 (FIR 65 taps y biquad LP 4 kHz)
% Requiere el firmware con comandos BENCH y SWP (bench_filtros.c). Cerrar el monitor de PlatformIO antes.
clear; close all; clc;
puerto = "COM3";                       % <-- cambiar si es otro
raiz   = fileparts(fileparts(fileparts(mfilename('fullpath'))));
hdr    = fullfile(raiz,'parte2_firmware','parte2','src','coef_filtros.h');

s = serialport(puerto, 921600, "Timeout", 10);
try, setDTR(s,false); setRTS(s,false); catch, end
pause(2.5); flush(s);

%% 1) Benchmark
writeline(s,"BENCH");
t0 = tic; linea = "";
while toc(t0) < 30
    if s.NumBytesAvailable > 0
        linea = readline(s); fprintf('%s\n', strtrim(linea));
        if contains(linea,"BENCH fin"), break; end
    else, pause(0.05); end
end

%% 2) Barrido
pause(1); flush(s);
writeline(s,"SWP");
mag = uint8('MT418'); ult = zeros(1,5,'uint8'); t0 = tic;
while toc(t0) < 20
    b = read(s,1,"uint8");
    ult = [ult(2:end) b];
    if isequal(ult,mag), break; end
end
if ~isequal(ult,mag), clear s; error('No llego la cabecera MT418'); end
fs  = double(read(s,1,"uint32"));
N   = double(read(s,1,"uint32"));
blk = double(read(s,1,"uint32"));
nb  = N/blk;
d   = read(s, nb*3*blk, "single");
clear s;
d = reshape(double(d), blk, 3, nb);
x  = reshape(d(:,1,:),[],1);
yf = reshape(d(:,2,:),[],1);
yq = reshape(d(:,3,:),[],1);

%% 3) Referencia en MATLAB con los mismos coeficientes
txt = fileread(hdr);
tk  = regexp(txt,'FIR_H\[[^\]]*\]\s*=\s*\{([^}]*)\}','tokens','once');
h   = str2double(strsplit(strrep(strtrim(tk{1}),'f',''),','));
h   = h(~isnan(h));
tk  = regexp(txt,'BQ_LP\[[^\]]*\]\s*=\s*\{([^}]*)\}','tokens','once');
c   = str2double(strsplit(strrep(strtrim(tk{1}),'f',''),',')); c = c(~isnan(c));
yf_ref = filter(h,1,x);
yq_ref = filter(c(1:3),[1 c(4) c(5)],x);
fprintf('\nFIR   : error max ESP32 vs MATLAB = %.3e\n', max(abs(yf-yf_ref)));
fprintf('Biquad: error max ESP32 vs MATLAB = %.3e\n', max(abs(yq-yq_ref)));

%% 4) Respuesta en frecuencia medida con el barrido (envolvente)
n  = (0:N-1)'; f = n/N*fs/2;
W  = 256;
ex = movmax(abs(x),W); 
rf = 20*log10(movmax(abs(yf),W)./ex);
rq = 20*log10(movmax(abs(yq),W)./ex);
w  = linspace(0,pi,2000);
Hf = abs(polyval(fliplr(h),exp(-1j*w)).*exp(1j*w*(numel(h)-1)));
z  = exp(-1j*w);
Hq = abs((c(1)+c(2)*z+c(3)*z.^2)./(1+c(4)*z+c(5)*z.^2));
fig = figure('Position',[100 100 900 600]);
subplot(2,1,1); plot(n/fs,x,'k'); hold on; plot(n/fs,yf,'b'); plot(n/fs,yq,'r');
xlabel('t (s)'); ylabel('amplitud'); legend('entrada','FIR ESP32','biquad ESP32'); grid on;
title('Barrido 0 -> 8 kHz filtrado en el ESP32');
subplot(2,1,2); plot(f,rf,'b'); hold on; plot(f,rq,'r');
plot(w/pi*fs/2,20*log10(Hf+eps),'b--'); plot(w/pi*fs/2,20*log10(Hq+eps),'r--');
ylim([-80 5]); xlim([0 fs/2]); grid on; xlabel('f (Hz)'); ylabel('|H| (dB)');
legend('FIR medida','biquad medida','FIR teorica','biquad teorica','Location','southwest');
d_out = fullfile(raiz,'datos','resultados','p8'); if ~exist(d_out,'dir'), mkdir(d_out); end
saveas(fig, fullfile(d_out,'p8e_barrido_esp32.png'));
save(fullfile(d_out,'p8e_barrido_esp32.mat'),'x','yf','yq','yf_ref','yq_ref','fs');
