function R = mp3_codificar_senal(x, cfg)
% MP3_CODIFICAR_SENAL  Codifica x (+-1, mono) hasta los valores cuantizados, sin escribir el archivo.
%   Sigue la estructura del Codigo 1 de la guia y ademas decodifica localmente.
%   R.gi     : informacion de cada granulo (2 por trama)
%   R.y      : senal reconstruida (retardo de 1057 muestras)
%   R.scfsi, R.mdb, R.relleno, R.nbytes : datos por trama
x   = x(:);
st  = mp3_state_init(cfg);          % estado del codificador
sd  = mp3_state_init(cfg);          % estado del decodificador local
nFr = floor((numel(x) - cfg.delay) / 1152);
R.y = zeros(1152*nFr, 1);
R.scfsi = zeros(nFr, 4);   R.mdb = zeros(nFr, 1);   R.relleno = zeros(nFr, 1);   R.nbytes = zeros(nFr, 1);

for fr = 1:nFr
    st  = reserva_inicio_trama(st, cfg);
    pcm = get_frame(x, fr, cfg);
    for gr = 1:2
        [S, st]   = polyphase_analysis(pcm, gr, st, cfg);          % Problema 1
        [psy, st] = psymodel2(pcm, gr, st, cfg);                   % Problema 2
        if cfg.forzarLargo, psy.blockType = 0; end
        [xr, st]  = hybrid_mdct(S, psy.blockType, st, cfg);        % Problema 3
        xr        = alias_reduction(xr, psy.blockType);            % Problema 3
        [g, st]   = outer_loop(xr, psy, st, cfg);                  % Problema 4
        if gr == 1, gi = g; else, gi(2) = g; end
    end
    R.mdb(fr)    = st.res.mainDataBegin;
    R.nbytes(fr) = st.res.nbytes;
    [gi, R.scfsi(fr, :), R.relleno(fr), st] = reserva_fin_trama(gi, st, cfg);

    for gr = 1:2                                                    % decodificador local
        k  = 2*(fr - 1) + gr;
        if k == 1, R.gi = gi(1); else, R.gi(k) = gi(gr); end
        bt = gi(gr).block_type;
        xq = alias_reconstruction(mp3_descuantizar(gi(gr), cfg), bt);
        [S2, sd]  = hybrid_imdct(xq, bt, sd, cfg);
        [pcm2, sd] = polyphase_synthesis(S2, sd, cfg);
        R.y((k - 1)*576 + (1:576)) = pcm2;
    end
end
R.resFin = st.res.bits;
end
