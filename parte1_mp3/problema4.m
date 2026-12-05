function problema4()
% PROBLEMA4  Cuantificacion no uniforme, lazos de control y codificacion de Huffman (a-f).
%   Figuras en /datos/resultados/p4. Usa /datos/musica.wav y /datos/transitorios.wav.
raiz  = fileparts(mfilename('fullpath'));
datos = fullfile(raiz, '..', 'datos');
sal   = fullfile(datos, 'resultados', 'p4');
if ~exist(sal, 'dir'), mkdir(sal); end

fs  = 44100;
dur = 10;                                       % segundos que se codifican de cada senal
c128 = mp3_config(fs, 128);
c64  = mp3_config(fs, 64);
mus  = senal_prueba('musica', datos, fs);         mus = mus(1 : min(numel(mus), dur*fs));
tra  = senal_prueba('transitorios', datos, fs);   tra = tra(1 : min(numel(tra), dur*fs));

%% (a) Potencia 3/4 y desplazamiento -0.0946, con una fuente laplaciana
rng(0);
fprintf('(a) Umbral de decision entre 0 y 1: 0.5 + 0.0946 = %.4f = 2^(-3/4) = %.4f\n', 0.5946, 2^(-0.75));
fprintf('    escala b   %% de ceros   ECM sin desplazar   ECM con 0.0946   mejora (dB)   desplazamiento optimo\n');
des = (-0.1 : 0.005 : 0.3).';
for b = [0.3 1 3 10]                              % escala de la laplaciana, en pasos de cuantificacion
    u  = rand(4e5, 1) - 0.5;
    a  = abs(-b * sign(u) .* log(1 - 2*abs(u)));  % |x| con x laplaciana
    yc = a.^0.75;                                 % dominio comprimido
    e0 = mean((a - floor(yc + 0.5).^(4/3)).^2);
    e1 = mean((a - floor(yc + 0.4054).^(4/3)).^2);
    ecm = zeros(size(des));
    for k = 1:numel(des)
        ecm(k) = mean((a - floor(yc - des(k) + 0.5).^(4/3)).^2);
    end
    [~, kOpt] = min(ecm);
    fprintf('    %5.1f      %5.1f        %.5f            %.5f         %+.2f           %.3f\n', ...
            b, 100*mean(floor(yc + 0.4054) == 0), e0, e1, 10*log10(e0/e1), des(kOpt));
end

%% (b) Busqueda de global_gain: binaria frente a lineal
XR = espectros(mus(1 : min(numel(mus), 3*fs)), c128);          % MDCT de los primeros 3 s
presup = (8*floor(144*128000/fs) - 168) / 2;                   % bits medios por granulo a 128 kbit/s
nB = zeros(size(XR, 2), 1);   nL = nB;   igual = true;
for g = 1:size(XR, 2)
    xa = abs(XR(:, g));
    if max(xa) == 0, continue; end
    [g1, ~, ~, nB(g)] = inner_loop(xa, 0, presup, c128, false);
    [g2, ~, ~, nL(g)] = inner_loop(xa, 0, presup, c128, true);
    igual = igual && (g1 == g2);
end
k = nB > 0;
fprintf('(b) Presupuesto %d bits/granulo, %d granulos: binaria %.1f iteraciones (max %d); lineal %.1f (max %d); mismo resultado: %d\n', ...
        presup, sum(k), mean(nB(k)), max(nB), mean(nL(k)), max(nL), igual);

%% (c) Lazo externo: condiciones de parada y NMR antes y despues
fprintf('(c) Codificando musica a 64 kbit/s (%d s)...\n', dur);
R64 = mp3_codificar_senal(mus, c64);
resumen('    musica 64 kbit/s', R64, mus);
gi = R64.gi;
[~, g] = max([gi.iters] + 100*([gi.over] == 0) .* ([gi.block_type] == 0) .* ([gi.iters] > 1));
% (se prefiere un granulo largo que necesito varias iteraciones y termino sin distorsion audible)
nmrA = 10*log10(max(gi(g).nmr0(1:21), 1e-6));
nmrD = 10*log10(max(gi(g).nmr(1:21),  1e-6));
fig = figure('Name', 'P4c NMR');
stem(0:20, nmrA, 'filled', 'MarkerSize', 4); hold on;
stem(0:20, nmrD, 'filled', 'MarkerSize', 4);
plot([-0.5 20.5], [0 0], 'k--'); grid on; xlim([-0.5 20.5]);
xlabel('Banda de factores de escala'); ylabel('Relacion ruido a mascara NMR (dB)');
title(sprintf('NMR por banda, granulo %d (%d iteraciones, parada: %s)', g-1, gi(g).iters, strrep(gi(g).parada, '_', ' ')));
legend('Antes del lazo externo', 'Despues del lazo externo', 'Umbral (NMR = 0 dB)', 'Location', 'best');
guardar(fig, sal, 'p4c_nmr');
fprintf('    Granulo %d: bandas sobre el umbral %d -> %d; factores de escala: %s; preflag %d, scalefac_scale %d\n', ...
        g-1, sum(nmrA > 0), sum(nmrD > 0), sprintf('%d ', gi(g).scalefac), gi(g).preflag, gi(g).scalefac_scale);

%% (d) Regiones, tablas de Huffman y redundancia
fprintf('(d) Codificando musica a 128 kbit/s (%d s)...\n', dur);
R128 = mp3_codificar_senal(mus, c128);
resumen('    musica 128 kbit/s', R128, mus);
gi = R128.gi;
fprintf('    Lineas por granulo (media): big_values %.0f, count1 %.0f, ceros %.0f\n', ...
        mean(2*[gi.big_values]), mean(4*[gi.count1]), mean(576 - 2*[gi.big_values] - 4*[gi.count1]));
[cnt, c1] = histogramas(gi, c128);
fprintf('    tabla   linbits     pares    L media (bits)   entropia H (bits)   redundancia L-H\n');
hu = c128.huf;
for t = 1:31
    n = cnt(:, t+1);   N = sum(n);
    if N == 0, continue; end
    L  = hu.len{t+1};   nx = size(L, 1);
    Mx = zeros(16);     Mx(1:nx, 1:nx) = L;
    Lm = sum(n .* Mx(:)) / N;
    p  = n(n > 0) / N;
    H  = -sum(p .* log2(p));
    fprintf('    %3d      %2d     %8d      %6.3f            %6.3f            %6.3f\n', t, hu.linbits(t+1), N, Lm, H, Lm - H);
end
nomb = 'AB';
for t = 1:2
    n = c1(:, t);   N = sum(n);
    if N == 0, continue; end
    Lm = sum(n .* hu.c1len(t, :).') / N;
    p  = n(n > 0) / N;
    H  = -sum(p .* log2(p));
    fprintf('    count1 %c       %8d      %6.3f            %6.3f            %6.3f   (por cuadrupla)\n', nomb(t), N, Lm, H, Lm - H);
end

%% (e) scfsi: bits ahorrados en el fragmento musical
for caso = 1:2
    if caso == 1, R = R64; nom = '64'; else, R = R128; nom = '128'; end
    ah  = sum([R.gi.scfsi_ahorro]);
    p2  = sum([R.gi.part2_length]);
    tot = sum([R.gi.part2_3_length]);
    fprintf('(e) Musica a %s kbit/s: scfsi ahorra %d bits (%.1f bits/trama); %.1f %% de los bits de factores de escala, %.3f %% del total. Tramas con algun grupo compartido: %.0f %%\n', ...
            nom, ah, ah/size(R.scfsi, 1), 100*ah/max(ah + p2, 1), 100*ah/tot, 100*mean(any(R.scfsi, 2)));
end

%% (f) Reserva de bits: ocupacion trama a trama junto con la PE
fprintf('(f) Codificando transitorios a 128 kbit/s (%d s)...\n', dur);
RT = mp3_codificar_senal(tra, c128);
resumen('    transitorios 128 kbit/s', RT, tra);
graf_reserva(RT, fs, 'Transitorios a 128 kbit/s', sal, 'p4f_reserva_transitorios');
graf_reserva(R128, fs, 'Musica a 128 kbit/s', sal, 'p4f_reserva_musica');
gi  = RT.gi;
cor = [gi.block_type] == 2;
fprintf('    Bits por granulo: media %.0f; granulos cortos %.0f; granulos largos %.0f; maximo %d (media disponible %.0f)\n', ...
        mean([gi.part2_3_length]), mean([gi(cor).part2_3_length]), mean([gi(~cor).part2_3_length]), ...
        max([gi.part2_3_length]), (8*mean(RT.nbytes) - 168)/2);
fprintf('    Reserva maxima usada: %d bits (limite %d); bits de relleno: %d (%.2f %% del archivo)\n', ...
        8*max(RT.mdb), 8*511, sum(RT.relleno), 100*sum(RT.relleno)/(8*sum(RT.nbytes)));
end

% -------------------------------------------------------------------------
function XR = espectros(x, cfg)
% Coeficientes MDCT (bloques largos) de cada granulo de x.
nG = floor(numel(x) / 576);
st = mp3_state_init(cfg);
XR = zeros(576, nG);
for g = 1:nG
    [S, st]  = polyphase_analysis(x((g-1)*576 + (1:576)), 1, st, cfg);
    [xr, st] = hybrid_mdct(S, 0, st, cfg);
    XR(:, g) = alias_reduction(xr, 0);
end
end

function resumen(etq, R, x)
% Tasa, SNR de la decodificacion local, iteraciones y condiciones de parada.
gi  = R.gi;
ret = 1057;                                        % retardo banco + MDCT
L   = numel(R.y) - ret - 2000;
a   = x(2001 : L);   b = R.y(2001 + ret : L + ret);
tasa = 8*sum(R.nbytes) / (576*numel(gi)/44100) / 1000;
fprintf('%s: %.2f kbit/s, SNR %.2f dB, %.0f bits/granulo, %.1f iteraciones del lazo externo\n', ...
        etq, tasa, 10*log10(sum(a.^2)/sum((a - b).^2)), mean([gi.part2_3_length]), mean([gi.iters]));
par = {gi.parada};
fprintf('        Parada: sin distorsion %d, todas amplificadas %d, limite de factor de escala %d, silencio %d, max. iteraciones %d\n', ...
        sum(strcmp(par, 'sin_distorsion')), sum(strcmp(par, 'todas_amplificadas')), ...
        sum(strcmp(par, 'limite_factor_escala')), sum(strcmp(par, 'silencio')), sum(strcmp(par, 'max_iter')));
fprintf('        Granulos con preflag %d, con scalefac_scale %d, con bandas sobre el umbral al final %d (de %d)\n', ...
        sum([gi.preflag]), sum([gi.scalefac_scale]), sum([gi.over] > 0), numel(gi));
end

function [cnt, c1] = histogramas(gi, cfg)
% cnt(simbolo, tabla+1): veces que cada par (min(x,15), min(y,15)) se codifico con cada tabla.
% c1(simbolo, 1..2)   : cuadruplas codificadas con las tablas A y B.
cnt = zeros(256, 32);
c1  = zeros(16, 2);
for k = 1:numel(gi)
    g    = gi(k);
    bigv = 2*g.big_values;
    if bigv > 0
        [r1, r2] = huff_regiones(g, cfg);
        pos = (0:2:bigv-2).';
        reg = 1 + (pos >= r1) + (pos >= r2);
        t   = reshape(g.table_select(reg), [], 1);
        sim = min(g.ix(1:2:bigv), 15) + 16*min(g.ix(2:2:bigv), 15) + 1;
        cnt = cnt + accumarray([sim, t + 1], 1, [256 32]);
    end
    if g.count1 > 0
        q4 = reshape(g.ix(bigv+1 : bigv + 4*g.count1), 4, []);
        p  = (8*q4(1,:) + 4*q4(2,:) + 2*q4(3,:) + q4(4,:) + 1).';
        c1(:, g.count1table_select + 1) = c1(:, g.count1table_select + 1) + accumarray(p, 1, [16 1]);
    end
end
end

function graf_reserva(R, fs, titulo, sal, nombre)
gi  = R.gi;
nFr = numel(R.mdb);
tF  = (0:nFr-1).' * 1152/fs;
tG  = (0:numel(gi)-1).' * 576/fs;
fig = figure('Name', ['P4f ' titulo], 'Position', [80 80 900 600]);
tiledlayout(fig, 2, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
nexttile;
yyaxis left;
stairs(tF, 8*R.mdb, 'LineWidth', 1); ylabel('Reserva al inicio de la trama (bits)'); ylim([0 4400]);
yyaxis right;
plot(tG, [gi.pe], 'LineWidth', 0.8); ylabel('Entropia perceptual PE');
grid on; xlabel('Tiempo (s)'); xlim([0 tG(end)]);
title([titulo ': ocupacion de la reserva y PE']);
legend('Reserva (main\_data\_begin x 8)', 'PE', 'Location', 'northoutside', 'Orientation', 'horizontal');
nexttile;
plot(tG, [gi.part2_3_length], 'LineWidth', 0.8); hold on;
plot(tG([1 end]), (8*mean(R.nbytes) - 168)/2 * [1 1], 'k--'); grid on;
xlabel('Tiempo (s)'); ylabel('Bits usados por granulo'); xlim([0 tG(end)]);
title('Bits asignados a cada granulo (part2\_3\_length)');
legend('Bits usados', 'Media disponible', 'Location', 'northoutside', 'Orientation', 'horizontal');
guardar(fig, sal, nombre);
end

function guardar(fig, carpeta, nombre)
ejes = findall(fig, 'Type', 'axes');
for k = 1:numel(ejes)
    try, ejes(k).Toolbar.Visible = 'off'; catch, end
end
drawnow;
exportgraphics(fig, fullfile(carpeta, [nombre '.pdf']), 'ContentType', 'vector');
exportgraphics(fig, fullfile(carpeta, [nombre '.png']), 'Resolution', 200);
end
