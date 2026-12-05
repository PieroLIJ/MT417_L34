% Problema 10(c)/(d): ADPCM en el ESP32. Mide ciclos por muestra y compara el flujo codificado, bit a bit, con el de MATLAB.
% Requiere el firmware con el comando ADPCMB. Cerrar el monitor de PlatformIO antes.
clear; close all; clc;
puerto = "COM3";
s = serialport(puerto, 921600, "Timeout", 10);
try, setDTR(s,false); setRTS(s,false); catch, end
pause(2.5); flush(s);
writeline(s,"ADPCMB");
t0 = tic; l = "";
while toc(t0) < 20
    if s.NumBytesAvailable > 0
        l = strtrim(readline(s)); if strlength(l) > 0, fprintf('%s\n', l); end
        if contains(l,"ADPCMB listo"), break; end
    else, pause(0.05); end
end
mag = uint8('MT420'); ult = zeros(1,5,'uint8'); t0 = tic;
while toc(t0) < 10
    ult = [ult(2:end) read(s,1,"uint8")];
    if isequal(ult,mag), break; end
end
if ~isequal(ult,mag), clear s; error('No llego la cabecera MT420'); end
nb = double(read(s,1,"uint32")); cod = read(s,nb,"uint8")'; clear s;

% Senal de prueba identica a la del firmware (enteros, xorshift32)
NB = 8; N = NB*505; st = uint64(2463534242); M = uint64(4294967295); x = zeros(N,1);
for n = 0:N-1
    st = bitand(bitxor(st,bitshift(st,13)),M);
    st = bitxor(st,bitshift(st,-17));
    st = bitand(bitxor(st,bitshift(st,5)),M);
    saw = mod(n*37,2001)-1000; noi = double(bitand(bitshift(st,-24),uint64(255)))-128;
    x(n+1) = saw*20 + noi*4;
end
ref = ima_adpcm_enc(x,256);
dif = sum(ref(:) ~= cod(:));
fprintf('\nFlujo ADPCM: %d bytes del ESP32 frente a %d de MATLAB -> %d bytes distintos\n', numel(cod), numel(ref), dif);
y = ima_adpcm_dec(cod,256);
fprintf('SNR MATLAB (decodificando el flujo del ESP32) = %.2f dB\n', 10*log10(sum(x.^2)/sum((x-y).^2)));
