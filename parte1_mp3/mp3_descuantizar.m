function xr = mp3_descuantizar(g, cfg)
% MP3_DESCUANTIZAR  Recuantificacion de la ec. (10): devuelve los 576 coeficientes MDCT.
q  = cfg.q;
bt = g.block_type;
if bt == 2, bnd = q.bandS; idx = q.idxS; nsf = 36; else, bnd = q.bandL; idx = q.idxL; nsf = 21; end
nb  = size(bnd, 1);
sfm = 0.5 + 0.5*g.scalefac_scale;
ex  = zeros(nb, 1);   ex(1:nsf) = g.scalefac;
if g.preflag && bt ~= 2, ex(1:22) = ex(1:22) + q.pretab; end
paso = 2^((g.global_gain - 210) / 4);
gan  = ones(nb, 1);
if bt == 2 && isfield(g, 'subblock_gain')        % ganancia por ventana (la usan otros codificadores)
    gan = repmat(2.^(-2 * g.subblock_gain(:)), 13, 1);
end
xo   = g.ix.^(4/3) .* paso .* gan(idx) .* 2.^(-sfm * ex(idx));
xo(g.sgn) = -xo(g.sgn);
if bt == 2
    xr = zeros(576, 1);
    xr(q.ordC) = xo;                 % deshace el reordenamiento de bloque corto
else
    xr = xo;
end
end
