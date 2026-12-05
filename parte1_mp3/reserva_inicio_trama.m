function st = reserva_inicio_trama(st, cfg)
% RESERVA_INICIO_TRAMA  Tamano de la trama (con relleno) y bits disponibles.
%   Bytes por trama = 144*R/fs; el relleno (padding) agrega 1 byte cuando el resto acumulado lo pide.
R     = 1000 * cfg.bitrate;
bytes = floor(144 * R / cfg.fs);
dif   = mod(144 * R, cfg.fs);
rs    = st.res;
rs.rest = rs.rest - dif;
pad = 0;
if rs.rest < 0
    pad = 1;
    rs.rest = rs.rest + cfg.fs;
end
rs.padding  = pad;
rs.nbytes   = bytes + pad;
rs.slotBits = 8*rs.nbytes - 32 - 136 - 16*cfg.crc;   % menos cabecera, CRC e informacion lateral (mono)
rs.meanBits = rs.slotBits / 2;                    % media por granulo
rs.max      = min(8*511, max(0, 7680 - 8*rs.nbytes));   % limite de la reserva
rs.mainDataBegin = rs.bits / 8;                   % puntero main_data_begin (bytes)
st.res = rs;
end
