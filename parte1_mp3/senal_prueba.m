function x = senal_prueba(nombre, datos, fs)
% Lee /datos/<nombre>.wav; si no existe, genera un sustituto sintetico.
arch = fullfile(datos, [nombre '.wav']);
if exist(arch, 'file')
    [x, fsw] = audioread(arch);
    x = x(:, 1);
    if fsw ~= fs, error('%s debe estar muestreado a %d Hz (esta a %d Hz)', arch, fs, fsw); end
    return;
end
t = (0:3*fs-1).' / fs;
switch nombre
    case 'tono'            % senal valida: se guarda en /datos
        rng(11);
        x = 0.5*sin(2*pi*1000*t) + 10^(-70/20)*randn(numel(t), 1);
        audiowrite(arch, x, fs, 'BitsPerSample', 16);
        fprintf('    [aviso] se genero %s\n', arch);
    case 'musica'          % SUSTITUTO: acorde con armonicos + ruido debil
        rng(12);
        x = zeros(numel(t), 1);
        for f0 = [220 277.18 329.63]
            for h = 1:12
                x = x + (1/h) * sin(2*pi*f0*h*t + 2*pi*rand);
            end
        end
        x = 0.5*x/max(abs(x)) + 0.003*randn(numel(t), 1);
        fprintf('    [aviso] falta musica.wav: se usa un acorde sintetico. REEMPLAZAR por un fragmento real.\n');
    case 'transitorios'    % SUSTITUTO: rafagas de ruido con caida exponencial
        rng(13);
        x = 10^(-60/20) * randn(numel(t), 1);
        L = round(0.08*fs);
        env = exp(-(0:L-1).' / (0.012*fs));
        for t0 = 0.31 : 0.4 : 2.8
            i0 = round(t0*fs);
            r  = diff([0; randn(L, 1)]);               % ruido con enfasis en agudos
            x(i0 + (1:L)) = x(i0 + (1:L)) + 0.7 * env .* r / max(abs(r));
        end
        fprintf('    [aviso] falta transitorios.wav: se usan rafagas sinteticas. REEMPLAZAR por castanuelas o percusion real.\n');
end
end
