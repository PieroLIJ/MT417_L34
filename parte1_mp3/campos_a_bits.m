function bits = campos_a_bits(val, n)
% CAMPOS_A_BITS  Concatena campos de longitud variable, MSB primero.
%   val(k) se escribe con n(k) bits; los campos con n = 0 se omiten.
val = val(:);   n = n(:);
k   = n > 0;    val = val(k);   n = n(k);
if isempty(n), bits = zeros(0, 1); return; end
fin  = cumsum(n);
ini  = fin - n;
bits = zeros(fin(end), 1);
for b = 1:max(n)                         % b-esimo bit de cada campo, desde el mas significativo
    k = n >= b;
    bits(ini(k) + b) = bitand(floor(val(k) ./ 2.^(n(k) - b)), 1);
end
end
