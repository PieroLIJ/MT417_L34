function [x, fs] = p7_capturar(s, seg)
% P7_CAPTURAR  Pide al ESP32 'seg' segundos de audio crudo del INMP441.
%   [x, fs] = p7_capturar(s, seg)   s viene de p7_abrir
% x queda normalizado a [-1, 1) (24 bits con signo / 2^23), columna.
% Protocolo: la PC envia "CAP n\n"; el ESP32 responde con la cabecera
%   'MT417' + fs (uint32) + N (uint32) + bits (uint8) y luego N muestras de 3 bytes.
flush(s);
s.Timeout = seg + 15;
write(s, uint8(sprintf('CAP %d\n', seg)), 'uint8');

magic = uint8('MT417');
ventana = zeros(1, 5, 'uint8');
n = 0;
while true
    b = read(s, 1, 'uint8');
    ventana = [ventana(2:end) b];
    n = n + 1;
    if isequal(ventana, magic), break; end
    if n > 5000
        error('No llego la cabecera. Verifique que el ESP32 corre el programa nuevo y que el monitor serie esta cerrado.');
    end
end
h  = read(s, 9, 'uint8');
fs = double(typecast(uint8(h(1:4)), 'uint32'));
N  = double(typecast(uint8(h(5:8)), 'uint32'));
fprintf('Capturando %d muestras (%.1f s) a fs = %d Hz ...\n', N, N/fs, fs);
raw = read(s, 3*N, 'uint8');

b = reshape(double(raw), 3, []);
v = b(1,:) + 256*b(2,:) + 65536*b(3,:);
v(v >= 2^23) = v(v >= 2^23) - 2^24;      % complemento a 2 de 24 bits
x = v(:) / 2^23;
end
