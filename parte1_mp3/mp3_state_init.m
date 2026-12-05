function st = mp3_state_init(cfg)
% MP3_STATE_INIT  Memorias del codificador/decodificador.
st.fifo = zeros(512, 1);    % FIFO X del banco de analisis (X[0] = muestra mas nueva)
st.V    = zeros(1024, 1);   % FIFO V del banco de sintesis

% --- Transformada hibrida (Problema 3) ---
st.mdctPrev = zeros(18, 32);   % muestras de subbanda del granulo anterior (codificador)
st.imdctOv  = zeros(18, 32);   % mitad pendiente de solapar y sumar (decodificador)

% --- Reserva de bits y relleno de trama (Problema 4) ---
st.res.bits = 0;             % bits guardados en la reserva
st.res.rest = 0;             % acumulador de la regla de relleno (padding)

% --- Escritura del flujo de bits (Problema 5) ---
st.bs.main = zeros(0, 1);    % bits de datos principales que aun no caben en una trama emitida
st.bs.hdr  = {};             % cabecera + CRC + informacion lateral de las tramas pendientes
st.bs.slot = [];             % bits de datos principales que caben en cada trama pendiente

% --- Modelo psicoacustico (Problema 2) ---
if isfield(cfg, 'psy')
    st.psy.X1   = zeros(6, 1);              % FFT larga del granulo anterior (lineas 0..5)
    st.psy.X2   = zeros(6, 1);              % FFT larga de hace dos granulos
    st.psy.nb1  = zeros(63, 1);             % umbral nb del granulo anterior
    st.psy.nb2  = zeros(63, 1);             % umbral nb de hace dos granulos
    st.psy.tipo = 0;                        % tipo de bloque provisional del granulo actual
    st.psy.pend = [];                       % analisis ya hecho del granulo actual
    st.psy.cola = zeros(cfg.psy.hist, 1);   % ultimas muestras de la trama anterior
end
end
