function bytes = ima_adpcm_enc(x, nBlockAlign)
% Codificador IMA ADPCM mono, bloques de nBlockAlign bytes (por defecto 256).
% x: muestras enteras de 16 bits. Devuelve columna uint8. Las muestras sobrantes se descartan.
if nargin < 2, nBlockAlign = 256; end
[T, IT] = ima_tablas();
spb = (nBlockAlign-4)*2 + 1;
x = double(x(:)); nb = floor(numel(x)/spb);
bytes = zeros(nb*nBlockAlign,1,'uint8');
for b = 1:nb
    seg = x((b-1)*spb + (1:spb));
    pred = seg(1); idx = 0; base = (b-1)*nBlockAlign;
    bytes(base+(1:2)) = typecast(int16(pred),'uint8');
    bytes(base+3) = idx; bytes(base+4) = 0;
    codes = zeros(spb-1,1);
    for n = 2:spb
        d = seg(n) - pred; sg = 0;
        if d < 0, sg = 8; d = -d; end
        st = T(idx+1); c = 0; vp = floor(st/8);
        if d >= st, c = c+4; d = d-st; vp = vp+st; end
        st = floor(st/2);
        if d >= st, c = c+2; d = d-st; vp = vp+st; end
        st = floor(st/2);
        if d >= st, c = c+1; vp = vp+st; end
        if sg, pred = pred - vp; else, pred = pred + vp; end
        pred = min(max(pred,-32768),32767);
        c = c + sg; codes(n-1) = c;
        idx = min(max(idx + IT(mod(c,8)+1), 0), 88);
    end
    bytes(base+4+(1:(spb-1)/2)) = uint8(codes(1:2:end) + 16*codes(2:2:end));
end
end
