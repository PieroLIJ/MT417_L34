function crc = crc16_mp3(bits)
% CRC16_MP3  CRC-16 de la norma: polinomio x^16 + x^15 + x^2 + 1 (0x8005), valor inicial 0xFFFF.
%   En Layer III cubre los 16 ultimos bits de la cabecera y la informacion lateral.
crc = 65535;
for k = 1:numel(bits)
    alto = floor(crc / 32768);                  % bit 15
    crc  = mod(2*crc, 65536);
    if xor(alto, bits(k))
        crc = bitxor(crc, 32773);               % 0x8005
    end
end
end
