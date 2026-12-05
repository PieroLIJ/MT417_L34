function R = psy_recorrer(x, cfg)
% PSY_RECORRER  Ejecuta el modelo psicoacustico sobre toda la senal x (+-1).
%   R.pe(i), R.tipo(i) : PE y tipo de bloque del granulo i
%   R.A{i}             : estructura completa del granulo i
%   R.t(i)             : instante central del granulo i en segundos
st  = mp3_state_init(cfg);
nFr = floor((numel(x) - cfg.delay) / 1152);
nG  = 2 * nFr;
R.pe = zeros(nG, 1);   R.tipo = zeros(nG, 1);   R.A = cell(nG, 1);
i = 0;
for fr = 1:nFr
    pcm = get_frame(x, fr, cfg);
    for gr = 1:2
        [psy, st] = psymodel2(pcm, gr, st, cfg);
        i = i + 1;
        R.pe(i) = psy.pe;   R.tipo(i) = psy.blockType;   R.A{i} = psy;
    end
end
R.t = (576*(0:nG-1).' - 240) / cfg.fs;
end
