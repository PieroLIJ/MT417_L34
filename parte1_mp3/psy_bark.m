function z = psy_bark(f)
% PSY_BARK  Tasa de bandas criticas en Bark, ecuacion (2) de la guia. f en Hz.
z = 13*atan(0.00076*f) + 3.5*atan((f/7500).^2);
end
