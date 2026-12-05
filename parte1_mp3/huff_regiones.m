function [r1, r2] = huff_regiones(g, cfg)
% HUFF_REGIONES  Linea (base 0) donde empiezan las regiones 1 y 2 de big_values.
if g.block_type == 0
    r1 = cfg.sfbLargo(g.region0_count + 2);
    r2 = cfg.sfbLargo(min(g.region0_count + g.region1_count + 2, 22) + 1);
else
    r1 = 36;
    r2 = 576;
end
end
