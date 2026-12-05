function problema6()
% PROBLEMA6  Evaluacion del codec: tasa, distorsion, calidad y complejidad (incisos a-f).
%   Figuras y archivos en /datos/resultados/p6. Estimulos de la prueba de escucha en
%   /datos/escucha/estimulos; las respuestas (prueba_escucha.m) se leen de /datos/escucha/respuestas.
%   Codificador maduro de referencia (solo para comparar, inciso e): /datos/lame/<senal>_<tasa>.mp3
raiz  = fileparts(mfilename('fullpath'));
datos = fullfile(raiz, '..', 'datos');
sal   = fullfile(datos, 'resultados', 'p6');
dMp3  = fullfile(sal, 'mp3');
dEst  = fullfile(datos, 'escucha', 'estimulos');
dResp = fullfile(datos, 'escucha', 'respuestas');
dLame = fullfile(datos, 'lame');
for c = {sal, dMp3, dEst, dResp}
    if ~exist(c{1}, 'dir'), mkdir(c{1}); end
end

fs      = 44100;
tasas   = [64 96 128 192];
nombres = {'tono', 'musica', 'transitorios'};
dur     = 10;                    % segundos por senal
retP    = 1057;                  % retardo codificador + decodificador propios (muestras)
retL    = 1105;                  % retardo de LAME (576) + decodificador (529)
cfg     = mp3_config(fs, 128);
nS = numel(nombres);   nT = numel(tasas);

%% Codificacion y decodificacion de todo (codec propio y LAME)
X = cell(nS, 1);   Y = cell(nS, nT);   YL = cell(nS, nT);
bytes = zeros(nS, nT);   bytesL = nan(nS, nT);   tEnc = zeros(nS, nT);   tDec = zeros(nS, nT);
M = struct('snr', cell(nS, nT), 'snrseg', [], 'nmr', [], 'nmrPos', []);   ML = M;
hayLame = false(nS, nT);
fprintf('Codificando %d senales a %d tasas...\n', nS, nT);
for s = 1:nS
    x = senal_prueba(nombres{s}, datos, fs);
    x = x(1 : min(numel(x), dur*fs));
    X{s} = x;
    for k = 1:nT
        arch = fullfile(dMp3, sprintf('%s_%d.mp3', nombres{s}, tasas(k)));
        tic;  mp3_encode(x, arch, tasas(k));  tEnc(s, k) = toc;
        d = dir(arch);   bytes(s, k) = d.bytes;
        tic;  y = mp3_decode(arch);           tDec(s, k) = toc;
        [xa, Y{s, k}] = alinear(x, y, retP);
        M(s, k) = metricas_codec(xa(2001:end), Y{s, k}(2001:end), cfg);

        archL = fullfile(dLame, sprintf('%s_%d.mp3', nombres{s}, tasas(k)));
        if exist(archL, 'file')
            hayLame(s, k) = true;
            d = dir(archL);   bytesL(s, k) = d.bytes;
            yl = mp3_decode(archL);
            [xa, YL{s, k}] = alinear(x, yl, retL);
            ML(s, k) = metricas_codec(xa(2001:end), YL{s, k}(2001:end), cfg);
        end
    end
end

%% (a) Tamano, razon de compresion y tasa efectiva
fprintf('(a) senal          tasa   bytes     PCM 16 bits   razon de compresion   tasa efectiva (kbit/s)\n');
for s = 1:nS
    nMue = 1152 * floor((numel(X{s}) - cfg.delay) / 1152);      % muestras realmente codificadas
    for k = 1:nT
        fprintf('    %-13s  %3d   %7d     %7d          %5.2f : 1            %7.3f\n', nombres{s}, tasas(k), ...
                bytes(s, k), 2*nMue, 2*nMue / bytes(s, k), 8*bytes(s, k) / (nMue/fs) / 1000);
    end
end

%% (b) SNR global, SNR segmentada y NMR media en funcion de la tasa
fprintf('(b) senal          tasa   SNR (dB)   SNR segmentada (dB)   NMR media (dB)   granulos con NMR > 0 (%%)\n');
for s = 1:nS
    for k = 1:nT
        fprintf('    %-13s  %3d    %6.2f        %6.2f             %6.2f              %5.1f\n', nombres{s}, tasas(k), ...
                M(s, k).snr, M(s, k).snrseg, M(s, k).nmr, M(s, k).nmrPos);
    end
end
fig = figure('Name', 'P6b metricas', 'Position', [60 60 1000 380]);
tiledlayout(fig, 1, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
campos = {'snr', 'snrseg', 'nmr'};
ejeY   = {'SNR global (dB)', 'SNR segmentada (dB)', 'NMR media (dB)'};
for c = 1:3
    nexttile;
    for s = 1:nS
        plot(tasas, [M(s, :).(campos{c})], '-o', 'LineWidth', 1); hold on;
    end
    if c == 3, plot(tasas([1 end]), [0 0], 'k--'); end
    grid on; xticks(tasas); xlabel('Tasa (kbit/s)'); ylabel(ejeY{c}); title(ejeY{c});
    if c == 1, legend(nombres, 'Location', 'best'); end
end
guardar(fig, sal, 'p6b_metricas');

%% (c) Espectrogramas del original, del codificado a 64 kbit/s y del error
for s = 2:3
    x = X{s}(1 : numel(Y{s, 1}));   y = Y{s, 1};
    n = min(numel(x), 6*fs);                              % hasta 6 s para que se vea el detalle
    [Sx, f, t] = espectrograma(x(1:n), fs);
    Sy = espectrograma(y(1:n), fs);
    Se = espectrograma(y(1:n) - x(1:n), fs);
    ref = max(Sx(:));
    fig = figure('Name', ['P6c espectrogramas ' nombres{s}], 'Position', [60 40 900 950]);
    tiledlayout(fig, 3, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
    tit = {'Original', 'Codificado a 64 kbit/s', 'Error (codificado - original)'};
    SS  = {Sx, Sy, Se};
    for c = 1:3
        nexttile;
        imagesc(t, f/1000, SS{c} - ref, [-100 0]); axis xy; colormap(gca, 'parula');
        ylim([0 22.05]); xlabel('Tiempo (s)'); ylabel('Frecuencia (kHz)');
        title(sprintf('%s: %s', nombres{s}, tit{c}));
        cb = colorbar;   cb.Label.String = 'Nivel (dB re. maximo del original)';
    end
    guardar(fig, sal, ['p6c_espectrogramas_' nombres{s}], 'image');

    % Limitacion de ancho de banda y huecos espectrales, para cada tasa
    fprintf('(c) %s:\n', nombres{s});
    for k = 1:nT
        Sk = espectrograma(Y{s, k}(1:n), fs);
        Px = mean(10.^(Sx/10), 2);   Pk = mean(10.^(Sk/10), 2);
        banda = floor(f / 500) + 1;                        % bandas de 500 Hz
        Bx = accumarray(banda, Px);   Bk = accumarray(banda, Pk);
        llega = find(10*log10(Bk ./ Bx) > -10 & 10*log10(Bx / max(Bx)) > -90, 1, 'last');
        alto  = f > 4000;
        cel   = Sx(alto, :) > ref - 70;                    % celdas con senal apreciable
        hueco = cel & (Sk(alto, :) < Sx(alto, :) - 20);    % celdas "apagadas" por el codec
        fprintf('    %3d kbit/s: ancho de banda efectivo %.1f kHz; huecos espectrales sobre 4 kHz: %.1f %% de las celdas con senal\n', ...
                tasas(k), 0.5*llega, 100*sum(hueco(:)) / max(sum(cel(:)), 1));
    end
end

% Pre-eco: zoom temporal alrededor del primer ataque de la senal de transitorios
x = X{3}(1 : numel(Y{3, 1}));
atq = detectar_ataques(x, fs);
atq = atq(atq > 0.06*fs & atq < numel(x) - 0.05*fs);
if ~isempty(atq)
    [~, q] = max(arrayfun(@(a) max(abs(x(a : a + 400))), atq));     % el ataque mas fuerte
    j  = (atq(q) - round(0.040*fs) : atq(q) + round(0.020*fs)).';
    tm = (j - atq(q)) / fs * 1000;
    fig = figure('Name', 'P6c pre-eco', 'Position', [60 60 900 650]);
    tiledlayout(fig, 3, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
    nexttile; plot(tm, x(j)); grid on; xlim([-40 20]);
    title('Transitorios: original alrededor de un ataque'); ylabel('Amplitud');
    nexttile; plot(tm, Y{3, 1}(j)); grid on; xlim([-40 20]);
    title('Codificado a 64 kbit/s'); ylabel('Amplitud');
    nexttile; plot(tm, Y{3, 1}(j) - x(j)); hold on; plot(tm, Y{3, 4}(j) - x(j)); grid on; xlim([-40 20]);
    title('Error de codificacion (el ruido antes de t = 0 es el pre-eco)');
    xlabel('Tiempo respecto al ataque (ms)'); ylabel('Amplitud');
    legend('64 kbit/s', '192 kbit/s', 'Location', 'northwest');
    guardar(fig, sal, 'p6c_preeco');
end

%% (d) Prueba de escucha: estimulos y analisis de las respuestas
% Estimulos por senal: referencia, ancla (paso-bajo de 3.5 kHz), codec propio a 4 tasas y LAME a 64 kbit/s.
hLP = pasobajo(3500, fs, 801);
for s = 1:nS
    carp = fullfile(dEst, nombres{s});
    if ~exist(carp, 'dir'), mkdir(carp); end
    n   = min(cellfun(@numel, Y(s, :)));
    if hayLame(s, 1), n = min(n, numel(YL{s, 1})); end
    ini = 2001;                                            % sin el arranque del codec
    x   = X{s}(ini : n);
    est = struct('nombre', {'referencia', 'ancla'}, 'y', {x, conv(x, hLP, 'same')});
    for k = 1:nT
        est(end+1) = struct('nombre', sprintf('propio_%d', tasas(k)), 'y', Y{s, k}(ini : n)); %#ok<AGROW>
    end
    if hayLame(s, 1)
        est(end+1) = struct('nombre', 'lame_64', 'y', YL{s, 1}(ini : n));                     %#ok<AGROW>
    end
    rampa = min(1, (0:numel(x)-1).' / (0.02*fs));          % fundidos de 20 ms
    rampa = rampa .* flipud(rampa);
    for q = 1:numel(est)
        audiowrite(fullfile(carp, [est(q).nombre '.wav']), max(min(est(q).y .* rampa, 1), -1), fs, 'BitsPerSample', 16);
    end
end
fprintf('(d) Estimulos de la prueba de escucha generados en %s\n', dEst);
analizar_escucha(dResp, sal, nombres);

%% (e) Comparacion con un codificador maduro (LAME) a igual tasa
if any(hayLame(:))
    fprintf('(e) senal          tasa   bytes propio/LAME    SNR propio/LAME (dB)   SNRseg propio/LAME (dB)   NMR propio/LAME (dB)\n');
    for s = 1:nS
        for k = 1:nT
            if ~hayLame(s, k), continue; end
            fprintf('    %-13s  %3d   %7d / %7d      %6.2f / %6.2f         %6.2f / %6.2f          %6.2f / %6.2f\n', nombres{s}, tasas(k), ...
                    bytes(s, k), bytesL(s, k), M(s, k).snr, ML(s, k).snr, M(s, k).snrseg, ML(s, k).snrseg, M(s, k).nmr, ML(s, k).nmr);
        end
    end
    fig = figure('Name', 'P6e propio vs LAME', 'Position', [60 60 900 380]);
    tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
    for c = [1 3]
        nexttile;
        for s = 2:3
            plot(tasas, [M(s, :).(campos{c})],  '-o',  'LineWidth', 1); hold on;
            plot(tasas, [ML(s, :).(campos{c})], '--s', 'LineWidth', 1);
        end
        grid on; xticks(tasas); xlabel('Tasa (kbit/s)'); ylabel(ejeY{c}); title(ejeY{c});
        if c == 1, legend('musica, propio', 'musica, LAME', 'transitorios, propio', 'transitorios, LAME', 'Location', 'best'); end
    end
    guardar(fig, sal, 'p6e_propio_vs_lame');
    % Ancho de banda de LAME a 64 kbit/s (explica parte de la diferencia)
    for s = 2:3
        n  = min([numel(X{s}), numel(YL{s, 1}), 6*fs]);
        [Sx, f] = espectrograma(X{s}(1:n), fs);
        Sk = espectrograma(YL{s, 1}(1:n), fs);
        Bx = accumarray(floor(f/500) + 1, mean(10.^(Sx/10), 2));
        Bk = accumarray(floor(f/500) + 1, mean(10.^(Sk/10), 2));
        llega = find(10*log10(Bk ./ Bx) > -10 & 10*log10(Bx / max(Bx)) > -90, 1, 'last');
        fprintf('    LAME a 64 kbit/s, %s: ancho de banda efectivo %.1f kHz\n', nombres{s}, 0.5*llega);
    end
else
    fprintf('(e) No hay archivos de LAME en %s: se omite la comparacion.\n', dLame);
end

%% (f) Tiempo por bloque con el perfilador de MATLAB y factor de tiempo real
x    = X{2};
tmp  = fullfile(dMp3, 'perfil_tmp.mp3');
profile clear;  profile on;
mp3_encode(x, tmp, 128);
profile off;   P = profile('info');
bEnc = {'polyphase_analysis', 'psymodel2', 'hybrid_mdct', 'alias_reduction', 'outer_loop', 'format_frame'};
eEnc = {'Banco polifasico', 'Modelo psicoacustico', 'MDCT', 'Reduccion de alias', 'Cuantif. y Huffman (lazos)', 'Formateo del flujo'};
tE   = tiempos(P, bEnc);
totE = tiempos(P, {'mp3_encode'});

profile clear;  profile on;
mp3_decode(tmp);
profile off;   P = profile('info');
bDec = {'mp3_decode>huff_leer', 'mp3_descuantizar', 'alias_reconstruction', 'hybrid_imdct', 'polyphase_synthesis'};
eDec = {'Huffman', 'Recuantificacion', 'Reconstruccion de alias', 'IMDCT', 'Banco de sintesis'};
tD   = tiempos(P, bDec);
totD = tiempos(P, {'mp3_decode'});
tD(end+1) = max(totD - sum(tD), 0);   eDec{end+1} = 'Cabeceras, inf. lateral y resto';

fig = figure('Name', 'P6f tiempos', 'Position', [60 60 1000 420]);
tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
nexttile; barh(100*tE/totE); set(gca, 'YTick', 1:numel(eEnc), 'YTickLabel', eEnc, 'YDir', 'reverse'); grid on;
xlabel('% del tiempo del codificador'); title('Codificador: tiempo por bloque');
nexttile; barh(100*tD/totD); set(gca, 'YTick', 1:numel(eDec), 'YTickLabel', eDec, 'YDir', 'reverse'); grid on;
xlabel('% del tiempo del decodificador'); title('Decodificador: tiempo por bloque');
guardar(fig, sal, 'p6f_tiempos');

durAud = numel(Y{2, 3}) / fs;
fprintf('(f) Codificador (musica, 128 kbit/s), %% del tiempo por bloque:\n');
for q = 1:numel(eEnc), fprintf('      %-28s %5.1f %%\n', eEnc{q}, 100*tE(q)/totE); end
fprintf('    Decodificador, %% del tiempo por bloque:\n');
for q = 1:numel(eDec), fprintf('      %-28s %5.1f %%\n', eDec{q}, 100*tD(q)/totD); end
fprintf('    Sin perfilador: codificar %.1f s de audio toma %.2f s (factor de tiempo real %.1fx); decodificar toma %.2f s (%.1fx)\n', ...
        durAud, tEnc(2, 3), durAud/tEnc(2, 3), tDec(2, 3), durAud/tDec(2, 3));
fprintf('    El decodificador es %.1f veces mas rapido que el codificador.\n', tEnc(2, 3)/tDec(2, 3));
end

% -------------------------------------------------------------------------
function [xa, ya] = alinear(x, y, ret)
% Quita el retardo del codec y deja las dos senales del mismo largo.
n  = min(numel(x), numel(y) - ret);
xa = x(1:n);
ya = y(ret + 1 : ret + n);
end

function [S, f, t] = espectrograma(x, fs)
% Espectrograma en dB: ventana de Hann de 1024, avance de 256 (sin toolbox).
N = 1024;   H = 256;
w = 0.5 * (1 - cos(2*pi*((0:N-1).' + 0.5) / N));
nF = floor((numel(x) - N) / H) + 1;
idx = (1:N).' + H*(0:nF-1);
Z = fft(x(idx) .* w);
S = 10*log10(abs(Z(1:N/2+1, :)).^2 + 1e-12);
f = (0:N/2).' * fs/N;
t = ((0:nF-1)*H + N/2) / fs;
end

function h = pasobajo(fc, fs, N)
% FIR paso-bajo por ventana de Hamming (N impar), para el ancla de la prueba de escucha.
m = (-(N-1)/2 : (N-1)/2).';
a = 2*fc/fs;
h = a * ones(N, 1);
k = m ~= 0;
h(k) = sin(pi*a*m(k)) ./ (pi*m(k));
h = h .* (0.54 + 0.46*cos(2*pi*m/(N-1)));
h = h / sum(h);
end

function t = tiempos(P, nombres)
% Tiempo total (s) que el perfilador atribuye a cada funcion.
todos = {P.FunctionTable.FunctionName};
tt    = [P.FunctionTable.TotalTime];
t     = zeros(1, numel(nombres));
for q = 1:numel(nombres)
    t(q) = sum(tt(strcmp(todos, nombres{q})));
end
end

function analizar_escucha(dResp, sal, nombres)
% Lee las respuestas de prueba_escucha.m y calcula media e intervalo de confianza del 95 %.
arch = dir(fullfile(dResp, '*.csv'));
if isempty(arch)
    fprintf('    Aun no hay respuestas. Ejecute prueba_escucha (una vez por oyente, minimo 5) y repita problema6.\n');
    return;
end
T = table();
for q = 1:numel(arch)
    T = [T; readtable(fullfile(arch(q).folder, arch(q).name), 'Delimiter', ',', 'TextType', 'char')]; %#ok<AGROW>
end
oyentes = unique(T.oyente);
fprintf('    Respuestas de %d oyente(s): %s\n', numel(oyentes), strjoin(oyentes.', ', '));
cond = {'referencia', 'ancla', 'propio_64', 'propio_96', 'propio_128', 'propio_192', 'lame_64'};
t975 = [12.71 4.30 3.18 2.78 2.57 2.45 2.36 2.31 2.26 2.23 2.20 2.18 2.16 2.14 2.13 2.12 2.11 2.10 2.09 2.09];
Med  = nan(numel(nombres), numel(cond));   IC = Med;
fprintf('    senal          condicion     n    media   desv.   IC 95 %%\n');
for s = 1:numel(nombres)
    for c = 1:numel(cond)
        v = T.nota(strcmp(T.senal, nombres{s}) & strcmp(T.condicion, cond{c}));
        if isempty(v), continue; end
        n = numel(v);
        Med(s, c) = mean(v);
        if n > 1, IC(s, c) = t975(min(n - 1, 20)) * std(v) / sqrt(n); else, IC(s, c) = 0; end
        fprintf('    %-13s  %-11s  %2d   %5.1f   %5.1f   +- %4.1f\n', nombres{s}, cond{c}, n, Med(s, c), std(v), IC(s, c));
    end
end
% Control: un oyente fiable da nota alta a la referencia oculta y baja al ancla
for q = 1:numel(oyentes)
    k = strcmp(T.oyente, oyentes{q});
    fprintf('    Oyente %-10s: referencia oculta %.0f, ancla %.0f (media)\n', oyentes{q}, ...
            mean(T.nota(k & strcmp(T.condicion, 'referencia'))), mean(T.nota(k & strcmp(T.condicion, 'ancla'))));
end
fig = figure('Name', 'P6d prueba de escucha', 'Position', [60 60 1000 420]);
b = bar(Med.');  hold on;  grid on;
for s = 1:numel(nombres)
    errorbar(b(s).XEndPoints, Med(s, :), IC(s, :), 'k', 'LineStyle', 'none');
end
set(gca, 'XTick', 1:numel(cond), 'XTickLabel', strrep(cond, '_', ' '));
ylim([0 105]); ylabel('Nota (0 a 100)');
title(sprintf('Prueba de escucha tipo MUSHRA: media e IC del 95 %% (%d oyentes)', numel(oyentes)));
legend(b, nombres, 'Location', 'southoutside', 'Orientation', 'horizontal');
guardar(fig, sal, 'p6d_escucha');
end

function guardar(fig, carpeta, nombre, tipo)
if nargin < 4, tipo = 'vector'; end
ejes = findall(fig, 'Type', 'axes');
for k = 1:numel(ejes)
    try, ejes(k).Toolbar.Visible = 'off'; catch, end
end
drawnow;
exportgraphics(fig, fullfile(carpeta, [nombre '.pdf']), 'ContentType', tipo, 'Resolution', 300);
exportgraphics(fig, fullfile(carpeta, [nombre '.png']), 'Resolution', 200);
end
