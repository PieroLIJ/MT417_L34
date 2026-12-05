function nErr = mp3_inyectar_errores(mp3In, mp3Out, ber, semilla)
% MP3_INYECTAR_ERRORES  Invierte bits al azar SOLO en los datos principales de un .mp3.
%   ber : probabilidad de error por bit (1e-5, 1e-4, ...). Cabeceras, CRC e informacion
%         lateral quedan intactas, asi que el decodificador sigue encontrando las tramas.
if nargin < 4, semilla = 1; end
tasas = [0 32 40 48 56 64 80 96 112 128 160 192 224 256 320];
fid  = fopen(mp3In, 'r');   data = fread(fid, inf, 'uint8=>double');   fclose(fid);
rng(semilla);
nErr = 0;
pos  = 1;
while pos + 3 <= numel(data)
    if ~(data(pos) == 255 && bitand(data(pos+1), 254) == 250), pos = pos + 1; continue; end
    iTasa = floor(data(pos+2) / 16);
    pad   = bitand(floor(data(pos+2) / 2), 1);
    L     = floor(144000 * tasas(iTasa + 1) / 44100) + pad;
    nCab  = 4 + 2*(bitand(data(pos+1), 1) == 0) + 17;
    if pos + L - 1 > numel(data), break; end
    j     = (pos + nCab : pos + L - 1).';                 % bytes de datos principales de la trama
    masc  = rand(numel(j), 8) < ber;                      % bits que se invierten
    if any(masc(:))
        data(j) = bitxor(data(j), masc * [128; 64; 32; 16; 8; 4; 2; 1]);
        nErr    = nErr + sum(masc(:));
    end
    pos = pos + L;
end
fid = fopen(mp3Out, 'w');   fwrite(fid, data, 'uint8');   fclose(fid);
end
