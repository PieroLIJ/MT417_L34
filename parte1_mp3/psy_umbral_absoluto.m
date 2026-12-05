function Tq = psy_umbral_absoluto(f)
% PSY_UMBRAL_ABSOLUTO  Umbral absoluto de audicion en dB SPL, ecuacion (3). f en Hz.
k  = f / 1000;
Tq = 3.64*k.^(-0.8) - 6.5*exp(-0.6*(k - 3.3).^2) + 1e-3*k.^4;
end
