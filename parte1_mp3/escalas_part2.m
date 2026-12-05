function [comp, bits] = escalas_part2(sf, bt, scfsi)
% ESCALAS_PART2  Elige scalefac_compress (el de menos bits) para los factores de escala.
%   scfsi : [] o vector de 4 banderas (grupos que no se transmiten en el granulo 2)
slen1 = [0 0 0 0 3 1 1 1 2 2 2 3 3 3 4 4];
slen2 = [0 1 2 3 0 1 2 3 1 2 3 1 2 3 2 3];
if bt ~= 2
    m1 = max(sf(1:11));    m2 = max(sf(12:21));   n1 = 11;   n2 = 10;
    if ~isempty(scfsi)
        n1 = 6*(1 - scfsi(1)) + 5*(1 - scfsi(2));
        n2 = 5*(1 - scfsi(3)) + 5*(1 - scfsi(4));
    end
else
    m1 = max(sf(1:18));    m2 = max(sf(19:36));   n1 = 18;   n2 = 18;
end
b  = n1*slen1 + n2*slen2;
b(~((m1 < 2.^slen1) & (m2 < 2.^slen2))) = Inf;
[bits, k] = min(b);
comp      = k - 1;
end
