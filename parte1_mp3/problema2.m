function problema2()
% PROBLEMA2  Modelo psicoacustico II (incisos a-f).
%   Figuras en /datos/resultados/p2. Senales de prueba en /datos:
%   tono.wav, musica.wav y transitorios.wav (mono o estereo, 44.1 kHz).
%   Si falta alguna, se usa un sustituto sintetico y se avisa.
raiz  = fileparts(mfilename('fullpath'));
datos = fullfile(raiz, '..', 'datos');
sal   = fullfile(datos, 'resultados', 'p2');
if ~exist(sal, 'dir'), mkdir(sal); end

fs  = 44100;
cfg = mp3_config(fs, 128);
p   = cfg.psy;

%% (a) Tasa de bandas criticas z(f) y umbral absoluto Tq(f)
f = logspace(log10(20), log10(20000), 2000).';
z = psy_bark(f);
T = psy_umbral_absoluto(f);

fig = figure('Name', 'P2a Bark');
semilogx(f, z, 'LineWidth', 1); grid on; xlim([20 20000]);
xlabel('Frecuencia (Hz)'); ylabel('Tasa de bandas criticas z (Bark)');
title('Tasa de bandas criticas z(f), ecuacion (2)');
guardar(fig, sal, 'p2a_bark');

fig = figure('Name', 'P2a Tq');
semilogx(f, T, 'LineWidth', 1); grid on; xlim([20 20000]); ylim([-10 100]);
xlabel('Frecuencia (Hz)'); ylabel('Umbral absoluto T_q (dB SPL)');
title('Umbral absoluto de audicion T_q(f), ecuacion (3)');
guardar(fig, sal, 'p2a_umbral_absoluto');

[Tmin, iMin] = min(T);
fprintf('(a) z(100)=%.2f, z(1000)=%.2f, z(10000)=%.2f Bark;  Tq minimo %.2f dB SPL en %.0f Hz\n', ...
        psy_bark(100), psy_bark(1000), psy_bark(10000), Tmin, f(iMin));
bordes = (0:32) * fs/64;                       % limites de las 32 subbandas uniformes
anchoB = diff(psy_bark(bordes));
fprintf('    Ancho de las subbandas uniformes en Bark: m=0: %.2f, m=1: %.2f, m=3: %.2f, m=10: %.2f, m=31: %.2f\n', ...
        anchoB(1), anchoB(2), anchoB(4), anchoB(11), anchoB(32));
fprintf('    Ancho medio de las 63 particiones: %.2f Bark (min %.2f, max %.2f)\n', ...
        mean(diff(p.bval)), min(diff(p.bval)), max(diff(p.bval)));
% Validacion de la transcripcion de la tabla: bval frente a la ecuacion (2)
ini  = [0; cumsum(p.nl(1:end-1))];             % primera linea de cada particion
fcen = (ini + (p.nl - 1)/2) * fs/1024;         % frecuencia central
fprintf('    Validacion: max |bval(tabla) - z(f central)| = %.2f Bark\n', max(abs(psy_bark(fcen) - p.bval)));

%% (b) Impredictibilidad: senoide estacionaria, ruido y fase aleatoria
t     = (0:3*fs-1).' / fs;
rng(3);
puro  = 0.5 * sin(2*pi*1000*t);
ruido = 0.1 * randn(numel(t), 1);
Rp    = psy_recorrer(puro,  cfg);   Ap = Rp.A{40};
Rr    = psy_recorrer(ruido, cfg);   Ar = Rr.A{40};
lin   = round(1000 / (fs/1024));               % linea de la FFT larga donde cae 1 kHz
fprintf('(b) Rangos: lineas 0-5 (0 a %.0f Hz) con FFT larga; 6-205 (%.0f a %.0f Hz) con FFT cortas; 206-512: c = 0.4\n', ...
        5*fs/1024, 6*fs/1024, 205*fs/1024);
fprintf('    Senoide de 1 kHz (linea %d): c = %.2e\n', lin, Ap.cw(lin + 1));
cwR = sum(Ar.cw(7:206) .* Ar.energy(7:206)) / sum(Ar.energy(7:206));
fprintf('    Ruido blanco: c medio ponderado por energia (lineas 6-205) = %.3f\n', cwR);
D = 2*pi*rand(2e5, 1);                         % diferencia entre fase real y predicha
fprintf('    Fase aleatoria con r = r^: c = |sen(D/2)|, media simulada %.3f (teorico 2/pi = %.3f)\n', ...
        mean(abs(sin(D/2))), 2/pi);
fprintf('    c a partir del cual t_b = 0: exp(-0.299/0.43) = %.3f;  con c = 0.4: t_b = %.3f\n', ...
        exp(-0.299/0.43), -0.299 - 0.43*log(0.4));

%% (c)(d) Tabla de valores intermedios en las particiones alrededor del tono
b = p.partL(lin + 1);
fprintf('(c)(d) Senoide de 1 kHz, particiones %d a %d (base 0):\n', b-3, b+1);
fprintf('    part    e_b        ec_b      ct_b/ec_b   t_b    SNR_b(dB)    n_b        thr_b\n');
for q = b-2 : b+2
    fprintf('    %3d  %9.3e  %9.3e   %7.4f   %5.3f   %6.2f   %9.3e  %9.3e\n', q-1, Ap.eb(q), Ap.ecb(q), ...
            Ap.ctb(q)/max(Ap.ecb(q), realmin), Ap.tb(q), Ap.snr(q), Ap.nb(q), Ap.thr(q));
end
fprintf('    SMR por banda de factores de escala (dB): %s\n', sprintf('%.1f ', Ap.smr));
fprintf('    Ruido blanco: t_b maximo = %.3f, SNR_b minima = %.2f dB\n', max(Ar.tb), min(Ar.snr));
fprintf('    Renormalizacion: norm(tabla)/norm(calculada = 1/sum s3): min %.2f, mediana %.2f, max %.2f\n', ...
        min(p.norm ./ p.normCalcL), median(p.norm ./ p.normCalcL), max(p.norm ./ p.normCalcL));

%% (e)(f) Tres senales de prueba: PE, tipos de bloque y figuras
nombres = {'tono', 'musica', 'transitorios'};
titulos = {'Tono puro con ruido de fondo', 'Fragmento musical denso', 'Fragmento con transitorios'};
tipoTxt = {'larga', 'inicio', 'corta', 'parada'};
flin    = (0:464).' * fs/1024;                 % frecuencia de cada linea con particion

fprintf('(e) PE y tipos de bloque (umbral PE > %d):\n', p.umbralPE);
for s = 1:3
    x = senal_prueba(nombres{s}, datos, fs);
    x = x(1 : min(numel(x), 20*fs));           % como maximo 20 s
    R = psy_recorrer(x, cfg);
    v = R.pe(5:end);                           % sin el arranque
    cuenta = accumarray(R.tipo(5:end) + 1, 1, [4 1]);
    fprintf('    %-13s: PE mediana %5.0f, maxima %5.0f, granulos con ataque %3d de %d;', ...
            nombres{s}, median(v), max(v), sum(v > p.umbralPE), numel(v));
    for q = 1:4, fprintf(' %s %d', tipoTxt{q}, cuenta(q)); end
    fprintf('\n');

    % Granulo que se grafica (sin contar el arranque desde silencio)
    if s == 3 && max(v) > p.umbralPE
        [~, g] = max(v);                       % transitorios: el ataque mas fuerte
    else
        [~, g] = min(abs(v - median(v)));      % resto: un granulo tipico (PE mediana)
    end
    g = g + 4;
    A = R.A{g};

    fig = figure('Name', ['P2f ' nombres{s}], 'Position', [80 40 900 1000]);
    tiledlayout(fig, 3, 1, 'TileSpacing', 'compact', 'Padding', 'compact');

    nexttile;
    espectro = 10*log10(max(A.energy(1:465), 1e-3));
    umbral   = 10*log10(A.thr(p.partL)  ./ p.nl(p.partL));     % umbral repartido por linea
    tq       = 10*log10(p.qthr(p.partL) ./ p.nl(p.partL));
    semilogx(flin(2:end), espectro(2:end)); hold on;
    semilogx(flin(2:end), umbral(2:end), 'LineWidth', 1.5);
    semilogx(flin(2:end), tq(2:end), '--', 'LineWidth', 1);
    grid on; xlim([40 20000]);
    xlabel('Frecuencia (Hz)'); ylabel('Energia por linea (dB)');
    title(sprintf('%s: espectro y umbrales, granulo %d (t = %.2f s, bloque %s)', ...
          titulos{s}, g-1, R.t(g), tipoTxt{A.blockType + 1}));
    legend('Espectro (FFT 1024)', 'Umbral de enmascaramiento', 'Umbral absoluto T_q (tabla)', ...
           'Location', 'southoutside', 'Orientation', 'horizontal');

    nexttile;
    stem(0:62, A.tb, 'filled', 'MarkerSize', 3); grid on; xlim([-0.5 62.5]); ylim([0 1.05]);
    xlabel('Particion b'); ylabel('Indice de tonalidad t_b');
    title('Indice de tonalidad por particion (1 = tonal, 0 = ruido)');

    nexttile;
    ii = 5:numel(R.pe);                        % sin el arranque desde silencio
    yyaxis left;
    plot(R.t(ii), R.pe(ii), 'LineWidth', 1); hold on;
    plot(R.t([5 end]), p.umbralPE*[1 1], '--');
    ylim([0 max(1.1*max(R.pe(ii)), 2200)]);
    ylabel('Entropia perceptual PE');
    yyaxis right;
    stairs(R.t(ii), R.tipo(ii), 'LineWidth', 1); ylim([-0.2 3.2]); yticks(0:3); yticklabels(tipoTxt);
    ylabel('Tipo de bloque');
    grid on; xlabel('Tiempo (s)'); xlim([R.t(5) R.t(end)]);
    title('Evolucion de la PE y tipo de bloque decidido');
    legend('PE', 'Umbral 1800', 'Tipo de bloque', 'Location', 'southoutside', 'Orientation', 'horizontal');

    guardar(fig, sal, ['p2f_' nombres{s}]);
end
end

function guardar(fig, carpeta, nombre)
% Guarda cada figura en PDF vectorial (para LaTeX) y en PNG.
ejes = findall(fig, 'Type', 'axes');
for k = 1:numel(ejes)                    % oculta la barra de herramientas de los ejes
    try, ejes(k).Toolbar.Visible = 'off'; catch, end
end
drawnow;
exportgraphics(fig, fullfile(carpeta, [nombre '.pdf']), 'ContentType', 'vector');
exportgraphics(fig, fullfile(carpeta, [nombre '.png']), 'Resolution', 200);
end
