function [gi, scfsi, relleno, st] = reserva_fin_trama(gi, st, cfg)
% RESERVA_FIN_TRAMA  Cierra la trama: scfsi (inciso e) y relleno de la reserva (inciso f).
%   gi      : los dos granulos de la trama
%   scfsi   : 4 banderas; 1 = el granulo 2 reutiliza los factores de escala del granulo 1
%   relleno : bits de relleno que se escriben al final de los datos principales
scfsi  = [0 0 0 0];
grupos = [1 6; 7 11; 12 16; 17 21];               % bandas 0-5, 6-10, 11-15, 16-20

% scfsi solo es valido si ninguno de los dos granulos es de bloque corto
if cfg.usarScfsi && gi(1).block_type ~= 2 && gi(2).block_type ~= 2 && ...
   gi(1).part2_3_length > 0 && gi(2).part2_3_length > 0
    a = gi(1).scalefac;   b = gi(2).scalefac;
    resto = b;                                    % solo cuentan las bandas que si se transmiten
    for k = 1:4
        j = grupos(k, 1) : grupos(k, 2);
        if all(a(j) == b(j))
            scfsi(k) = 1;
            resto(j) = 0;
        end
    end
    [comp, bits] = escalas_part2(resto, gi(2).block_type, scfsi);
    ahorro = gi(2).part2_length - bits;
    gi(2).scfsi_ahorro      = ahorro;
    gi(2).part2_length      = bits;
    gi(2).part2_3_length    = gi(2).part2_3_length - ahorro;
    gi(2).scalefac_compress = comp;
    st.res.bits = st.res.bits + ahorro;
end

% La reserva no puede superar su limite y debe quedar en bytes enteros
relleno = 0;
if st.res.bits > st.res.max
    relleno     = st.res.bits - st.res.max;
    st.res.bits = st.res.max;
end
sob = mod(st.res.bits, 8);
if sob > 0
    relleno     = relleno + sob;
    st.res.bits = st.res.bits - sob;
end
end
