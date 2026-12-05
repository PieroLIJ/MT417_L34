function bytes = pack_bits_msb(bits)
% PACK_BITS_MSB  Empaqueta bits (0/1) en bytes, el primero en el bit mas significativo.
bits = bits(:);
assert(mod(numel(bits), 8) == 0, 'El numero de bits debe ser multiplo de 8');
bytes = uint8(reshape(bits, 8, []).' * [128; 64; 32; 16; 8; 4; 2; 1]);
end
