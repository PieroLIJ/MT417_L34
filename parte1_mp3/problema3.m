function problema3()
% PROBLEMA3  MDCT, conmutacion de ventanas y reduccion de alias (incisos a-f).
%   Figuras en /datos/resultados/p3.
raiz  = fileparts(mfilename('fullpath'));
datos = fullfile(raiz, '..', 'datos');
sal   = fullfile(datos, 'resultados', 'p3');
if ~exist(sal, 'dir'), mkdir(sal); end

fs  = 44100;
cfg = mp3_config(fs, 64);
md  = cfg.mdct;
rng(0);

%% (a) Plegado (alias temporal) de la MDCT + IMDCT, N = 18
v = randn(36, 1);                       % bloque ya enventanado
y = md.CLi * (md.CL * v);               % IMDCT(MDCT(v)) con el factor 2/N
e1 = max(abs(y(1:18)  - (v(1:18)  - v(18:-1:1))));     % v[n] - v[N-1-n]
e2 = max(abs(y(19:36) - (v(19:36) + v(36:-1:19))));    % v[n] + v[3N-1-n]
fprintf('(a) IMDCT(MDCT(v)): 1a mitad = v[n] - v[N-1-n] (error %.1e); 2a mitad = v[n] + v[3N-1-n] (error %.1e)\n', e1, e2);

%% (b) Condicion (8) en cada frontera entre ventanas
% Mitades "efectivas": el bloque corto se comporta hacia afuera como
% [0 x6, subida corta x6, 1 x6] al entrar y [1 x6, bajada corta x6, 0 x6] al salir.
w    = md.win;
ini  = {w(1:18, 1), w(1:18, 2), w(1:18, 4), w(1:18, 4)};     % 1a mitad de los tipos 0,1,2,3
fin  = {w(19:36, 1), w(19:36, 2), w(19:36, 2), w(19:36, 4)}; % 2a mitad de los tipos 0,1,2,3
nomb = {'larga', 'inicio', 'corta', 'parada'};
pares = [0 0; 0 1; 1 2; 2 2; 2 3; 3 0; 3 1; 0 2; 0 3];       % las dos ultimas son ilegales
fprintf('(b) Frontera a -> b:   max|wa^2+wb^2-1|   max|alias|\n');
for q = 1:size(pares, 1)
    wa = fin{pares(q, 1) + 1};   wb = ini{pares(q, 2) + 1};
    c1 = max(abs(wa.^2 + wb.^2 - 1));
    c2 = max(abs(wa .* wa(18:-1:1) - wb .* wb(18:-1:1)));
    if q <= 7, nota = ''; else, nota = '   <- ilegal: no cumple'; end
    fprintf('    %-6s -> %-6s      %.1e          %.1e%s\n', nomb{pares(q,1)+1}, nomb{pares(q,2)+1}, c1, c2, nota);
end
fprintf('    Cortas entre si (N = 6): max|w^2[n]+w^2[n+6]-1| = %.1e\n', ...
        max(abs(md.winS(1:6).^2 + md.winS(7:12).^2 - 1)));

% Ida y vuelta MDCT -> IMDCT con una secuencia legal de tipos
sec = [0 0 1 2 2 3 0 1 2 3 1 2 2 2 3 0 0 1 2 3];
st  = mp3_state_init(cfg);
Sin = randn(18, 32, numel(sec));
err = 0;
for g = 1:numel(sec)
    [xr, st] = hybrid_mdct(Sin(:, :, g), sec(g), st, cfg);
    xr       = alias_reconstruction(alias_reduction(xr, sec(g)), sec(g));
    [So, st] = hybrid_imdct(xr, sec(g), st, cfg);
    if g > 1, err = max(err, max(max(abs(So - Sin(:, :, g-1))))); end   % retardo de 1 granulo
end
fprintf('    Ida y vuelta con secuencia legal de 20 granulos: error maximo %.1e\n', err);

%% (c) Inversion de frecuencia: donde cae un tono con y sin inversion
fprintf('(c) Linea MDCT de maxima energia de un tono en subbanda impar:\n');
n = (0:576*40-1).';
for f0 = [800 2300]
    x = 0.5 * sin(2*pi*f0*n/fs);
    for conInv = [1 0]
        c2 = cfg;
        if ~conInv, c2.mdct.inv = ones(18, 32); end
        [~, XR] = cadena(x, zeros(40, 1), c2, false, false);
        [~, lin] = max(mean(XR(:, 7:end).^2, 2));
        fprintf('    f0 = %4d Hz (linea esperada %d): inversion = %d -> linea %d\n', ...
                f0, floor(f0 / (fs/1152)), conInv, lin - 1);
    end
end

%% (d) Mariposas: ortogonalidad y barrido de un tono por una frontera
ci = [-0.6 -0.535 -0.33 -0.185 -0.095 -0.041 -0.0142 -0.0037];
cs = 1 ./ sqrt(1 + ci.^2);   ca = ci ./ sqrt(1 + ci.^2);
dev = 0;
for i = 1:8
    Rm  = [cs(i) ca(i); -ca(i) cs(i)];
    dev = max(dev, max(max(abs(Rm * Rm.' - eye(2)))));
end
fprintf('(d) Mariposas: max|R R^T - I| = %.1e; cs^2 + ca^2 = 1; angulos (grados): %s\n', ...
        dev, sprintf('%.2f ', atand(ci)));

sbF = 4;                                 % frontera entre las subbandas 3 y 4
fB  = sbF * fs/64;
df  = (-340:10:340).';   df(df == 0) = [];
rel = zeros(numel(df), 2);
n   = (0:576*30-1).';
for q = 1:numel(df)
    x = 0.5 * sin(2*pi*(fB + df(q))*n/fs);
    for mar = 0:1
        [~, XR] = cadena(x, zeros(30, 1), cfg, logical(mar), false);
        E   = mean(XR(:, 7:end).^2, 2);
        Eab = sum(E(18*(sbF-1) + (1:18)));     % subbanda de abajo
        Ear = sum(E(18*sbF     + (1:18)));     % subbanda de arriba
        if df(q) < 0, rel(q, mar+1) = Ear/Eab; else, rel(q, mar+1) = Eab/Ear; end
    end
end
fig = figure('Name', 'P3d alias');
plot(fB + df, 10*log10(rel(:, 1)), 'LineWidth', 1); hold on;
plot(fB + df, 10*log10(rel(:, 2)), 'LineWidth', 1); grid on;
plot([fB fB], [-70 0], 'k--');
xlabel('Frecuencia del tono (Hz)'); ylabel('Energia en la subbanda vecina / propia (dB)');
title(sprintf('Alias en la frontera entre las subbandas %d y %d (%.1f Hz)', sbF-1, sbF, fB));
legend('Sin mariposas', 'Con mariposas', 'Frontera', 'Location', 'south');
guardar(fig, sal, 'p3d_alias_frontera');
for d0 = [-150 -100 -60 -30]
    q = find(df == d0);
    fprintf('    Tono a %+4d Hz de la frontera: alias sin mariposas %.1f dB, con mariposas %.1f dB\n', ...
            d0, 10*log10(rel(q, 1)), 10*log10(rel(q, 2)));
end

%% (e) Resolucion en frecuencia y en tiempo
fprintf('(e) Bloque largo: %.2f Hz/linea, ventana %.2f ms, avance %.2f ms\n', fs/2/576, 1152/fs*1e3, 576/fs*1e3);
fprintf('    Bloque corto: %.2f Hz/linea, ventana %.2f ms, avance %.2f ms\n', fs/2/192, 384/fs*1e3, 192/fs*1e3);
fprintf('    Particiones (Problema 2): FFT larga %.2f Hz/linea; FFT corta %.2f Hz/linea\n', fs/1024, fs/256);

%% (f) Pre-eco: solo bloques largos frente a conmutacion adaptativa, a 64 kbit/s
% Usa el codificador completo (lazos del Problema 4) sobre los primeros 10 s.
x   = senal_prueba('transitorios', datos, fs);
x   = x(1 : min(numel(x), 10*fs));
cL  = cfg;   cL.forzarLargo = true;
fprintf('(f) Codificando transitorios a 64 kbit/s, solo bloques largos y con conmutacion...\n');
RL  = mp3_codificar_senal(x, cL);                 % solo bloques largos
RA  = mp3_codificar_senal(x, cfg);                % conmutacion adaptativa
R.tipo = [RA.gi.block_type].';
x   = x(1 : numel(RA.y));

% Retardo total de la cadena (banco + MDCT), medido con ruido blanco
r0  = 0.1 * randn(576*40, 1);
y0  = cadena(r0, zeros(40, 1), cfg, true, true);
NC  = 2^nextpow2(2*numel(r0));
cc  = real(ifft(fft(y0, NC) .* conj(fft(r0, NC))));
[~, iMax] = max(cc(1:4000));   ret = iMax - 1;
fprintf('    Retardo total banco + MDCT: %d muestras (%.2f ms)\n', ret, 1000*ret/fs);

eL = [RL.y(ret+1:end); zeros(ret, 1)] - x;        % error con el retardo compensado
eA = [RA.y(ret+1:end); zeros(ret, 1)] - x;
L  = numel(x) - ret - 2000;
fprintf('    SNR global: solo largos %.2f dB, adaptativo %.2f dB\n', ...
        10*log10(sum(x(2001:L).^2) / sum(eL(2001:L).^2)), 10*log10(sum(x(2001:L).^2) / sum(eA(2001:L).^2)));

atq = detectar_ataques(x, fs);
atq = atq(atq > 0.05*fs & atq < numel(x) - ret - 0.05*fs);
if isempty(atq)
    fprintf('    [aviso] no se detectaron ataques en la senal de transitorios; se omite el inciso (f).\n');
    return;
end
M10 = round(0.010 * fs);                                    % 10 ms = 441 muestras
EL = 0;   EA = 0;
for q = 1:numel(atq)
    idx = atq(q) - M10 : atq(q) - 1;
    EL  = EL + sum(eL(idx).^2);
    EA  = EA + sum(eA(idx).^2);
end
fprintf('    Ataques detectados: %d. Tipos: %d largas, %d inicio, %d cortas, %d parada\n', numel(atq), ...
        sum(R.tipo == 0), sum(R.tipo == 1), sum(R.tipo == 2), sum(R.tipo == 3));
fprintf('    Energia del error en los 10 ms previos al ataque: largos %.1f dB, adaptativo %.1f dB -> diferencia %.1f dB\n', ...
        10*log10(EL), 10*log10(EA), 10*log10(EL/EA));

% Perfil del error alrededor del ataque (promedio de todos los ataques, tramos de 1 ms)
B   = round(0.001 * fs);
kb  = (-30:9).';
pL  = zeros(numel(kb), 1);   pA = pL;
for q = 1:numel(atq)
    for j = 1:numel(kb)
        idx   = atq(q) + kb(j)*B + (0:B-1);
        pL(j) = pL(j) + sum(eL(idx).^2);
        pA(j) = pA(j) + sum(eA(idx).^2);
    end
end
fig = figure('Name', 'P3f pre-eco');
plot(kb + 0.5, 10*log10(pL / numel(atq) / B + 1e-20), 'LineWidth', 1); hold on;
plot(kb + 0.5, 10*log10(pA / numel(atq) / B + 1e-20), 'LineWidth', 1); grid on;
plot([0 0], ylim, 'k--');
xlabel('Tiempo respecto al ataque (ms)'); ylabel('Potencia del error (dB re plena escala)');
title('Pre-eco a 64 kbit/s: error de codificacion alrededor del ataque (promedio)');
legend('Solo bloques largos', 'Conmutacion adaptativa', 'Ataque', 'Location', 'northwest');
guardar(fig, sal, 'p3f_preeco');
end

% -------------------------------------------------------------------------
function [y, XR] = cadena(x, tipos, cfg, mariposas, sintetizar)
% Banco de analisis -> MDCT -> (mariposas) -> decodificador, sin cuantificar.
%   XR : 576 x nG coeficientes del codificador
nG = floor(numel(x) / 576);
st = mp3_state_init(cfg);
y  = zeros(nG*576, 1);
XR = zeros(576, nG);
for g = 1:nG
    bt       = tipos(g);
    [S, st]  = polyphase_analysis(x((g-1)*576 + (1:576)), 1, st, cfg);
    [xr, st] = hybrid_mdct(S, bt, st, cfg);
    if mariposas, xr = alias_reduction(xr, bt); end
    XR(:, g) = xr;
    if ~sintetizar, continue; end
    if mariposas, xr = alias_reconstruction(xr, bt); end
    [S2, st]  = hybrid_imdct(xr, bt, st, cfg);
    [pcm, st] = polyphase_synthesis(S2, st, cfg);
    y((g-1)*576 + (1:576)) = pcm;
end
end

function atq = detectar_ataques(x, fs)
% Muestra aproximada de cada ataque: salto de mas de 15 dB de la energia en
% tramos de 1.5 ms respecto de los 15 ms anteriores; separacion minima 100 ms.
B   = 64;
nB  = floor(numel(x) / B);
env = sum(reshape(x(1:nB*B), B, nB).^2, 1).';
atq = [];
ult = -inf;
for k = 11:nB
    ref = mean(env(k-10 : k-1)) + 1e-12;
    if env(k) > 31.6*ref && (k - ult) * B > 0.1*fs
        % Afina dentro de los dos ultimos tramos: primera muestra que supera
        % 5 veces el valor eficaz del fondo
        seg = x((k-2)*B + 1 : k*B);
        j   = find(abs(seg) > 5*sqrt(ref/B), 1);
        if isempty(j), j = B + 1; end
        atq(end+1, 1) = (k-2)*B + j;  %#ok<AGROW>
        ult = k;
    end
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
