function [psy, st] = psymodel2(pcm, gr, st, cfg)
% PSYMODEL2  Modelo psicoacustico II para el granulo gr de la trama pcm.
%   pcm : 1152 muestras + cfg.delay de adelanto (get_frame), en escala +-1
%   psy : resultados del granulo actual; psy.blockType = 0 larga, 1 inicio,
%         2 corta, 3 parada (codigos de block_type de la norma)
%
% Alineacion temporal: la MDCT del granulo g usa las muestras de subbanda de los
% granulos g-1 y g, y el banco polifasico retrasa unas 240 muestras. Por eso la
% ventana de 1024 del granulo g empieza en 576*g - 752 (g en base 0).
% Para decidir el tipo del granulo g hay que saber si en g+1 hay ataque: en cada
% llamada se analiza g+1 (de ahi el adelanto de 272 muestras) y se devuelve lo
% que se guardo de g en la llamada anterior.
p    = cfg.psy;
pcm  = pcm(:);
base = (gr - 1) * 576;
ext  = [st.psy.cola; pcm] * p.escala;       % 176 muestras previas + trama

if isempty(st.psy.pend)                     % primera llamada: analiza el granulo actual
    if base == 0
        seg0 = [zeros(576, 1); ext(1:448)];
    else
        seg0 = ext(base - 575 : base + 448);
    end
    [A0, st]    = psy_analizar(seg0, st, cfg);
    st.psy.pend = A0;
end

% Analisis del granulo siguiente (g+1)
[sig, st] = psy_analizar(ext(base + 1 : base + 1024), st, cfg);
ataque    = sig.pe > p.umbralPE;

% (e) Maquina de estados de conmutacion de ventanas
act = st.psy.tipo;                 % tipo provisional del granulo actual
if ~ataque
    if act == 2, nuevo = 3; else, nuevo = 0; end     % tras cortas viene parada
else
    nuevo = 2;                                       % el siguiente sera corto
    if act == 0, act = 1; end                        % larga  -> inicio
    if act == 3, act = 2; end                        % parada -> corta
end
st.psy.tipo = nuevo;

psy             = st.psy.pend;     % analisis del granulo actual
psy.blockType   = act;
psy.peSiguiente = sig.pe;
st.psy.pend     = sig;

if gr == 2                         % guarda el final de la trama para la siguiente
    st.psy.cola = pcm(1152 - p.hist + 1 : 1152);
end
end
