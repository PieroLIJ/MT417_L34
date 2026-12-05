function problema1()
% PROBLEMA1  Banco de filtros polifasico de analisis y sintesis (incisos a-e).
%   Genera las figuras en /datos/resultados/p1 e imprime las mediciones.
%   No usa ninguna toolbox.
raiz = fileparts(mfilename('fullpath'));
sal  = fullfile(raiz, '..', 'datos', 'resultados', 'p1');
if ~exist(sal, 'dir'), mkdir(sal); end

fs  = 44100;
cfg = mp3_config(fs, 128);
h   = cfg.h;
n   = (0:511).';

%% (a) Comprobacion numerica: forma polifasica = filtrado directo + diezmado por 32
rng(0);
x = randn(1152*4, 1);
S = banco_analisis_senal(x, cfg);
difMax = 0;
for m = 0:31
    hm = h .* cos((2*m + 1) * (n - 16) * pi/64);   % filtro de la subbanda m
    y  = filter(hm, 1, x);                         % filtrado directo
    yd = y(32:32:end);                             % diezmado por 32
    difMax = max(difMax, max(abs(yd - S(:, m+1))));
end
fprintf('(a) Diferencia maxima polifasico vs. directo: %.2e\n', difMax);
fprintf('    Multiplicaciones por muestra de entrada: directo %d, polifasico %d (reduccion %.1fx)\n', ...
        32*512/32, (512 + 32*64)/32, (32*512)/(512 + 32*64));

%% (c) Respuesta en magnitud del prototipo y de las 32 subbandas
NF  = 2^18;
f   = (0:NF/2).' * fs/NF;
H   = abs(fft(h, NF));   H = H(1:NF/2+1);
HdB = 20*log10(max(H/H(1), 1e-12));

f3     = f(find(HdB < -3.0103, 1));          % frecuencia de -3 dB
rech   = f >= fs/64;                         % banda de rechazo: desde el centro de la banda vecina
As     = -max(HdB(rech));                    % atenuacion minima en rechazo
fAs    = f(find(HdB < -As, 1));              % donde la caida alcanza ese nivel
fprintf('(c) Prototipo: f(-3 dB) = %.1f Hz (fs/128 = %.1f Hz)\n', f3, fs/128);
fprintf('    Atenuacion minima en banda de rechazo (f >= %.1f Hz): %.1f dB\n', fs/64, As);
fprintf('    Ancho de transicion (-3 dB a -%.1f dB): %.1f Hz\n', As, fAs - f3);

fig = figure('Name', 'P1c prototipo');
semilogx(f(2:end), HdB(2:end), 'LineWidth', 1); grid on;
xlim([20 fs/2]); ylim([-140 5]);
xlabel('Frecuencia (Hz)'); ylabel('Magnitud (dB)');
title('Respuesta en magnitud del prototipo h[n] (normalizada a 0 dB en DC)');
guardar(fig, sal, 'p1c_prototipo');

Hm = zeros(NF/2+1, 32);
for m = 0:31
    hm = h .* cos((2*m + 1) * (n - 16) * pi/64);
    A  = abs(fft(hm, NF));
    Hm(:, m+1) = A(1:NF/2+1);
end
HmdB = 20*log10(max(Hm, 1e-12));

fig = figure('Name', 'P1c subbandas');
pp = 2:16:numel(f);                      % un punto de cada 16 basta para el PDF
semilogx(f(pp), HmdB(pp, :)); grid on;
xlim([100 fs/2]); ylim([-120 5]);
xlabel('Frecuencia (Hz)'); ylabel('Magnitud (dB)');
title('Respuesta en magnitud de las 32 subbandas superpuestas');
guardar(fig, sal, 'p1c_subbandas_log', 'image');   % 32 curvas: PDF como imagen para que no pese

fig = figure('Name', 'P1c detalle');
plot(f, HmdB(:, 1:4), 'LineWidth', 1); grid on;
xlim([0 3000]); ylim([-120 5]);
xlabel('Frecuencia (Hz)'); ylabel('Magnitud (dB)');
title('Detalle de las subbandas 0 a 3 (solapamiento entre adyacentes)');
legend('m = 0', 'm = 1', 'm = 2', 'm = 3', 'Location', 'southeast');
guardar(fig, sal, 'p1c_subbandas_detalle');

% Solapamiento entre adyacentes (subbandas 1 y 2 como ejemplo)
[~, jF] = min(abs(f - 2*fs/64));     % frontera entre m=1 y m=2
[~, jC] = min(abs(f - 2.5*fs/64));   % centro de m=2
fprintf('    Frontera m=1/m=2 (%.1f Hz): %.2f dB y %.2f dB\n', f(jF), HmdB(jF, 2), HmdB(jF, 3));
fprintf('    Subbanda m=1 medida en el centro de m=2 (%.1f Hz): %.1f dB\n', f(jC), HmdB(jC, 2));
P   = 10*log10(sum(Hm.^2, 2));
sel = f > fs/128 & f < fs/2 - fs/128;
fprintf('    Rizado de sum|Hm|^2: %.4f dB pico a pico\n', max(P(sel)) - min(P(sel)));

%% (d) Tonos de 1, 5 y 10.5 kHz: energia por subbanda
t     = (0:fs-1).' / fs;                       % 1 s
tonos = [1000 5000 10500];
sen   = zeros(numel(t), 4);
for q = 1:3, sen(:, q) = sin(2*pi*tonos(q)*t); end
sen(:, 4) = sum(sen(:, 1:3), 2) / 3;
nombre = {'Tono de 1 kHz', 'Tono de 5 kHz', 'Tono de 10.5 kHz', 'Suma de los tres tonos'};

fig = figure('Name', 'P1d energia por subbanda');
for q = 1:4
    Sq = banco_analisis_senal(sen(:, q), cfg);
    Sq = Sq(17:end, :);                        % descarta el transitorio (512 muestras)
    E  = sum(Sq.^2, 1);
    [Emax, b] = max(E);
    EdB = 10*log10(max(E/Emax, 1e-14));
    subplot(2, 2, q);
    stem(0:31, EdB, 'filled', 'BaseValue', -140, 'MarkerSize', 3); grid on;
    xlim([-0.5 31.5]); ylim([-140 5]);
    xlabel('Subbanda m'); ylabel('Energia relativa (dB)');
    title(nombre{q});
    if q <= 3
        esperada = floor(tonos(q) / (fs/64));
        fuga = 10*log10((sum(E) - Emax) / Emax);
        fprintf('(d) %-17s: subbanda esperada %2d, maxima %2d, %.3f %% de la energia, fuga %.1f dB', ...
                nombre{q}, esperada, b-1, 100*Emax/sum(E), fuga);
        vec = [b-1, b+1];  vec = vec(vec >= 1 & vec <= 32);
        for v = vec
            fprintf(' | m=%d: %.1f dB', v-1, EdB(v));
        end
        fprintf('\n');
    end
end
guardar(fig, sal, 'p1d_energia_subbandas');

%% (e) Sintesis, retardo por correlacion cruzada y SNR de reconstruccion
rng(1);
pruebas = {randn(fs, 1) * 0.1, sen(:, 1), sen(:, 4)};
etiq    = {'Ruido blanco', 'Tono de 1 kHz', 'Suma de tonos'};

% El retardo se mide con ruido blanco: con senales periodicas la correlacion
% cruzada tiene picos repetidos cada periodo y el maximo es ambiguo.
xr = pruebas{1};
Sr = banco_analisis_senal(xr, cfg);
yr = banco_sintesis_senal(Sr, cfg);
L  = numel(yr);   xr = xr(1:L);
NC = 2^nextpow2(2*L);
r  = real(ifft(fft(yr, NC) .* conj(fft(xr, NC))));   % r[d] = sum y[n+d] x[n]
[~, iMax] = max(r(1:2000));
retardo   = iMax - 1;
fprintf('(e) Retardo analisis-sintesis medido: %d muestras (%.2f ms)\n', retardo, 1000*retardo/fs);

fig = figure('Name', 'P1e correlacion');
d = (retardo-20:retardo+20).';
stem(d, r(d+1) / r(iMax), 'filled', 'MarkerSize', 3); grid on;
xlabel('Desplazamiento d (muestras)'); ylabel('Correlacion cruzada normalizada');
title(sprintf('Correlacion cruzada entrada-salida (maximo en d = %d)', retardo));
guardar(fig, sal, 'p1e_correlacion');

for q = 1:3
    xq = pruebas{q};
    Sq = banco_analisis_senal(xq, cfg);
    yq = banco_sintesis_senal(Sq, cfg);
    L  = numel(yq);
    a  = xq(1025 : L - retardo - 1024);              % entrada (sin bordes)
    b  = yq(1025 + retardo : L - 1024);              % salida con el retardo compensado
    e  = b - a;
    fprintf('    %-14s: SNR de reconstruccion = %.2f dB\n', etiq{q}, 10*log10(sum(a.^2) / sum(e.^2)));
    if q == 1
        fig = figure('Name', 'P1e error');
        plot((0:numel(e)-1).'/fs, 1e6*e); grid on;
        xlabel('Tiempo (s)'); ylabel('Error de reconstruccion (\times 10^{-6})');
        title('Error de reconstruccion con ruido blanco, retardo compensado');
        guardar(fig, sal, 'p1e_error');
    end
end
end

function guardar(fig, carpeta, nombre, tipo)
% Guarda cada figura en PDF (vectorial salvo que se pida 'image') y en PNG.
if nargin < 4, tipo = 'vector'; end
ejes = findall(fig, 'Type', 'axes');
for k = 1:numel(ejes)                    % oculta la barra de herramientas de los ejes
    try, ejes(k).Toolbar.Visible = 'off'; catch, end
end
drawnow;
exportgraphics(fig, fullfile(carpeta, [nombre '.pdf']), 'ContentType', tipo, 'Resolution', 300);
exportgraphics(fig, fullfile(carpeta, [nombre '.png']), 'Resolution', 200);
end
