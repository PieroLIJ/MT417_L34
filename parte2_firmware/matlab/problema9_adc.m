% Problema 9(e): no linealidad del ADC1 del ESP32 con el DAC interno como fuente de tension conocida.
% CONEXION TEMPORAL: un cable de GPIO25 (DAC) a GPIO34 (graves), con el cursor del potenciometro de graves desconectado.
clear; close all; clc;
puerto = "COM3";
raiz = fileparts(fileparts(fileparts(mfilename('fullpath'))));
out  = fullfile(raiz,'datos','resultados','p9'); if ~exist(out,'dir'), mkdir(out); end
s = serialport(puerto, 921600, "Timeout", 10);
try, setDTR(s,false); setRTS(s,false); catch, end
pause(2.5); flush(s);
writeline(s,"ADCCAL");
D = zeros(0,2); t0 = tic;
while toc(t0) < 30
    if s.NumBytesAvailable > 0
        l = strtrim(readline(s));
        if startsWith(l,"ADC ") , v = sscanf(char(l),'ADC %f %f'); D(end+1,:) = v(:)'; end %#ok<SAGROW>
        if contains(l,"ADCCAL fin"), break; end
    else, pause(0.02); end
end
clear s;
code = D(:,1); raw = D(:,2); vdac = code/255*3.3;
ok = code >= 30 & code <= 200;                 % zona central, para la recta de referencia
p = polyfit(code(ok), raw(ok), 1);
inl = raw - polyval(p,code);
sat = find(raw >= 4090, 1);
lin = abs(inl) <= 0.01*4095;                   % dentro de +-1 % de la escala completa
iu = find(lin); lo = round(raw(iu(1))); hi = round(raw(iu(end)));
fprintf('Recta central: raw = %.3f * codigo + %.1f  (%.3f LSB por mV del DAC ideal)\n', p(1), p(2), p(1)*255/3300);
fprintf('Satura (raw >= 4090) desde el codigo %d (V ~ %.2f V)\n', sat, vdac(min(sat,end)));
fprintf('No linealidad maxima en la zona central: %.1f LSB\n', max(abs(inl(ok))));
fprintf('Zona util (+-1 %% FS): raw %d a %d  ->  enviar por serie:  ADCLIM %d %d\n', lo, hi, lo, hi);
fig = figure('Position',[100 100 900 650]);
subplot(2,1,1); plot(vdac,raw,'b.-'); hold on; plot(vdac,polyval(p,code),'r--'); grid on;
xlabel('V del DAC (V)'); ylabel('lectura del ADC (cuentas)'); legend('medida','recta (zona central)','Location','northwest'); title('ADC1 del ESP32: lectura frente a tension aplicada (12 dB)');
subplot(2,1,2); plot(vdac,inl,'b'); grid on; xlabel('V del DAC (V)'); ylabel('error respecto a la recta (LSB)'); title('No linealidad');
saveas(fig, fullfile(out,'p9_adc.png'));
save(fullfile(out,'p9_adc.mat'),'D','p','lo','hi');
