function ix = mp3_cuantizar(xra, gg)
% MP3_CUANTIZAR  Cuantificador no uniforme: is = nint((|xr|/paso)^(3/4) - 0.0946).
%   xra : |xr| ya amplificado por los factores de escala
%   gg  : global_gain; paso = 2^((gg - 210)/4)
paso = 2^((gg - 210) / 4);
ix   = floor((xra / paso).^0.75 + 0.4054);      % nint(y - 0.0946) = floor(y + 0.4054)
end
