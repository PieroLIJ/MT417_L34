function info = mp3_encode(wavIn, mp3Out, bitrate, opc)
% MP3_ENCODE  Codificador MPEG-1 Layer III: CBR, mono, 44.1 kHz (estructura del Codigo 1 de la guia).
%   mp3_encode('entrada.wav', 'salida.mp3', 128)
%   wavIn tambien puede ser un vector de muestras (+-1) a 44.1 kHz.
%   opc (opcional): estructura con campos de cfg a cambiar, p. ej. struct('crc', true).
%   info: granulos codificados y datos por trama (para analisis).

% Lectura y normalizacion
if ischar(wavIn) || isstring(wavIn)
    [x, fs] = audioread(wavIn);   x = x(:, 1);
else
    x = wavIn(:);   fs = 44100;
end
cfg = mp3_config(fs, bitrate);         % tablas normativas, tamanos, sfb
if nargin > 3
    campos = fieldnames(opc);
    for k = 1:numel(campos), cfg.(campos{k}) = opc.(campos{k}); end
end
st  = mp3_state_init(cfg);             % memorias: FIFO 512, MDCT previo, reserva
nFr = floor((numel(x) - cfg.delay) / 1152);
fid = fopen(mp3Out, 'w');
assert(fid > 0, 'No se pudo crear %s', mp3Out);
for fr = 1:nFr
    st  = reserva_inicio_trama(st, cfg);                           % bytes de la trama y relleno
    pcm = get_frame(x, fr, cfg);                                   % 1152 muestras + adelanto
    for gr = 1:2
        [S, st]      = polyphase_analysis(pcm, gr, st, cfg);       % Problema 1
        [psy, st]    = psymodel2(pcm, gr, st, cfg);                % Problema 2
        if cfg.forzarLargo, psy.blockType = 0; end
        [xr, st]     = hybrid_mdct(S, psy.blockType, st, cfg);     % Problema 3
        xr           = alias_reduction(xr, psy.blockType);         % Problema 3
        [g, st]      = outer_loop(xr, psy, st, cfg);               % Problema 4
        if gr == 1, gi = g; else, gi(2) = g; end
    end
    [bits, st, tr] = format_frame(gi, st, cfg);                    % Problema 5
    fwrite(fid, pack_bits_msb(bits), 'uint8');                     % empaquetado MSB primero
    if fr == 1, info.tr = tr; else, info.tr(fr) = tr; end
end
[bits, st] = format_flush(st);                                     %#ok<ASGLU>
fwrite(fid, pack_bits_msb(bits), 'uint8');
fclose(fid);
info.cfg = cfg;
info.gi  = [info.tr.gi];
info.nMuestras = 1152*nFr;
end
