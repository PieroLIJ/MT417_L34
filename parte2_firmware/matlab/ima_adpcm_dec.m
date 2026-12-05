function x = ima_adpcm_dec(bytes, nBlockAlign)
% Decodificador IMA ADPCM mono. Devuelve columna double con valores enteros de 16 bits.
if nargin < 2, nBlockAlign = 256; end
[T, IT] = ima_tablas();
spb = (nBlockAlign-4)*2 + 1;
bytes = double(bytes(:)); nb = floor(numel(bytes)/nBlockAlign);
x = zeros(nb*spb,1);
for b = 1:nb
    base = (b-1)*nBlockAlign;
    pred = bytes(base+1) + 256*bytes(base+2); if pred >= 32768, pred = pred - 65536; end
    idx = min(bytes(base+3),88);
    x((b-1)*spb+1) = pred;
    for n = 2:spb
        k = n-2; by = bytes(base+4+floor(k/2)+1);
        if mod(k,2) == 0, c = mod(by,16); else, c = floor(by/16); end
        st = T(idx+1); vp = floor(st/8);
        if bitand(c,4), vp = vp + st; end
        if bitand(c,2), vp = vp + floor(st/2); end
        if bitand(c,1), vp = vp + floor(st/4); end
        if bitand(c,8), pred = pred - vp; else, pred = pred + vp; end
        pred = min(max(pred,-32768),32767);
        idx = min(max(idx + IT(mod(c,8)+1), 0), 88);
        x((b-1)*spb+n) = pred;
    end
end
end
