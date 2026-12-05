function cfg = mp3_config(fs, bitrate)
% MP3_CONFIG  Tablas y constantes del codificador (por ahora: Problema 1).
%   cfg = mp3_config(fs, bitrate)
%   fs      : frecuencia de muestreo en Hz (44100)
%   bitrate : tasa en kbit/s (se usara desde el Problema 4)
if nargin < 2, bitrate = 128; end
raiz = fileparts(mfilename('fullpath'));   % funciona desde cualquier carpeta

cfg.fs      = fs;
cfg.bitrate = bitrate;

% --- Ventana de analisis C[i] de la norma ISO/IEC 11172-3 (512 coef.) ---
C = load(fullfile(raiz, 'tablas', 'C_analisis.txt'));
C = C(:);
assert(numel(C) == 512, 'La tabla C[i] debe tener 512 coeficientes');
cfg.C = C;

% --- Prototipo paso-bajo h[n] = (-1)^floor(n/64) * C[n]  (inciso a) ---
i = (0:511).';
cfg.h = C .* (-1).^floor(i/64);

% --- Matriz de analisis M[m][k] = cos((2m+1)(k-16)pi/64), 32x64 ---
m = (0:31).';
k = 0:63;
cfg.M = cos((2*m + 1) * (k - 16) * pi/64);

% --- Banco de sintesis de la norma ---
cfg.D = 32 * C;                               % ventana de sintesis D[i]
ii = (0:63).';
kk = 0:31;
cfg.N = cos((16 + ii) * (2*kk + 1) * pi/64);  % matriz de sintesis, 64x32

% Validacion de la transcripcion: el prototipo debe ser simetrico, h[n]=h[512-n]
assert(max(abs(cfg.h(2:512) - cfg.h(512:-1:2))) < 1e-12, ...
       'Tabla C[i] mal transcrita: el prototipo no es simetrico');

% --- Bandas de factores de escala a 44.1 kHz (limites en lineas MDCT) ---
cfg.sfbLargo = [0 4 8 12 16 20 24 30 36 44 52 62 74 90 110 134 162 196 238 288 342 418 576];
cfg.sfbCorto = [0 4 8 12 16 22 30 40 52 66 84 106 136 192];

% --- Transformada hibrida: MDCT, ventanas e inversion de frecuencia (Problema 3) ---
md = struct();
n  = 0:35;   k = (0:17).';
C0 = cos(pi/72 * (2*k + 1) * (2*n + 1 + 18));   % ec. (6) con N = 18: matriz 18x36
md.CL  = C0 / 9;      % MDCT larga; el factor 2/N = 1/9 va en el codificador
md.CLi = C0.';        % IMDCT larga (36x18), sin factor
n  = 0:11;   k = (0:5).';
C1 = cos(pi/24 * (2*k + 1) * (2*n + 1 + 6));    % ec. (6) con N = 6: matriz 6x12
md.CS  = C1 / 3;      % MDCT corta (2/N = 1/3)
md.CSi = C1.';

% Las cuatro ventanas de la norma; columna = block_type + 1
i = (0:35).';
w = zeros(36, 4);
w(:, 1)      = sin(pi/36 * (i + 0.5));                    % 0: larga (normal)
w(1:18, 2)   = sin(pi/36 * (i(1:18) + 0.5));              % 1: inicio
w(19:24, 2)  = 1;
w(25:30, 2)  = sin(pi/12 * (i(25:30) - 18 + 0.5));        %    (31:36 quedan en 0)
w(7:12, 4)   = sin(pi/12 * (i(7:12) - 6 + 0.5));          % 3: parada (1:6 quedan en 0)
w(13:18, 4)  = 1;
w(19:36, 4)  = sin(pi/36 * (i(19:36) + 0.5));
md.win  = w;                                              % la columna 3 no se usa
md.winS = sin(pi/12 * ((0:11).' + 0.5));                  % 2: corta (12 muestras, x3)

% Inversion de frecuencia: muestras impares de las subbandas impares
md.inv = ones(18, 32);
md.inv(2:2:18, 2:2:32) = -1;
cfg.mdct = md;

% --- Cuantificacion y codificacion de Huffman (Problema 4) ---
tab = fullfile(raiz, 'tablas');
qz  = struct();
qz.pretab = [0 0 0 0 0 0 0 0 0 0 0 1 1 1 1 2 2 3 3 3 2 0].';
% Bandas en el orden de codificacion, como [inicio fin) en base 0
qz.bandL = [cfg.sfbLargo(1:22).', cfg.sfbLargo(2:23).'];        % 22 bandas (la ultima sin factor de escala)
qz.bandS = zeros(39, 2);                                         % 13 bandas x 3 ventanas
qz.ordC  = zeros(576, 1);                                        % reordenamiento de bloque corto
kk = 0;
for b = 1:13
    ancho = cfg.sfbCorto(b+1) - cfg.sfbCorto(b);
    for w = 0:2
        qz.bandS(3*(b-1) + w + 1, :) = 3*cfg.sfbCorto(b) + [w*ancho, (w+1)*ancho];
        for l = cfg.sfbCorto(b) : cfg.sfbCorto(b+1) - 1
            kk = kk + 1;
            qz.ordC(kk) = 3*l + w + 1;       % xr(18*sb + 3*m + w + 1), con l = 6*sb + m
        end
    end
end
qz.idxL = zeros(576, 1);   qz.idxS = zeros(576, 1);              % banda de cada linea
for b = 1:22, qz.idxL(qz.bandL(b,1)+1 : qz.bandL(b,2)) = b; end
for b = 1:39, qz.idxS(qz.bandS(b,1)+1 : qz.bandS(b,2)) = b; end
cfg.q = qz;

% Tablas de Huffman: huff_param = [tabla base xlen linbits], huff_codigos = [tabla x y hlen codigo]
Pm = load(fullfile(tab, 'huff_param.txt'));
Cd = load(fullfile(tab, 'huff_codigos.txt'));
hu = struct();
hu.GRANDE = 1e6;                              % coste de un par que la tabla no puede representar
hu.len = cell(34, 1);   hu.cod = cell(34, 1);
hu.linbits = Pm(:, 4).';
for t = 0:33
    base = Pm(t+1, 2);
    if base == 0, continue; end
    f  = Cd(Cd(:, 1) == base, :);
    nx = Pm(t+1, 3);
    if t < 32
        L = zeros(nx);   K = zeros(nx);
        ii = sub2ind([nx nx], f(:, 2) + 1, f(:, 3) + 1);
    else
        L = zeros(1, 16);   K = zeros(1, 16);
        ii = f(:, 3) + 1;                     % indice 8v + 4w + 2x + y
    end
    L(ii) = f(:, 4);   K(ii) = f(:, 5);
    hu.len{t+1} = L;   hu.cod{t+1} = K;
    assert(abs(sum(2.^(-L(:))) - 1) < 1e-9, 'Tabla de Huffman %d mal transcrita (Kraft)', t);
end
hu.tabs = [0 1 2 3 5 6 7 8 9 10 11 12 13 15 16:31];              % tablas utilizables
nT      = numel(hu.tabs);
hu.HL2  = hu.GRANDE * ones(256, nT);          % longitud del par (x,y) <= 15: fila x + 16*y + 1
hu.lin  = zeros(1, nT);
hu.vmax = zeros(1, nT);                       % mayor valor representable
for j = 1:nT
    t = hu.tabs(j);
    if t == 0, hu.HL2(1, j) = 0; continue; end
    L  = hu.len{t+1};   nx = size(L, 1);
    Mx = hu.GRANDE * ones(16);   Mx(1:nx, 1:nx) = L;
    hu.HL2(:, j) = Mx(:);
    hu.lin(j)    = hu.linbits(t+1);
    if t < 16, hu.vmax(j) = nx - 1; else, hu.vmax(j) = 15 + 2^hu.lin(j) - 1; end
end
hu.c1len = [hu.len{33}; hu.len{34}];          % tablas A y B de count1

% Arboles binarios para decodificar (Problema 5): arbH{t+1}(nodo, bit+1) = nodo hijo,
% arbS{t+1}(nodo) = simbolo de la hoja (16*x + y, o el indice de la cuadrupla) o -1.
hu.arbH = cell(34, 1);   hu.arbS = cell(34, 1);
for t = 0:33
    L = hu.len{t+1};
    if isempty(L), continue; end
    K  = hu.cod{t+1};
    ch = zeros(2*numel(L), 2);   sy = -ones(2*numel(L), 1);   nn = 1;
    for a = 1:size(L, 1)
        for b = 1:size(L, 2)
            n = 1;
            for k = L(a, b)-1 : -1 : 0
                bit = bitand(floor(K(a, b) / 2^k), 1) + 1;
                if ch(n, bit) == 0
                    nn = nn + 1;
                    ch(n, bit) = nn;
                end
                n = ch(n, bit);
            end
            if t < 32, sy(n) = 16*(a - 1) + (b - 1); else, sy(n) = b - 1; end
        end
    end
    hu.arbH{t+1} = ch(1:nn, :);   hu.arbS{t+1} = sy(1:nn);
end
cfg.huf  = hu;

% --- Flujo de bits (Problema 5) ---
cfg.tasas = [0 32 40 48 56 64 80 96 112 128 160 192 224 256 320];   % kbit/s segun bitrate_index
cfg.crc   = false;           % true: agrega la verificacion CRC-16 (x^16 + x^15 + x^2 + 1)

cfg.forzarLargo = false;     % true: ignora la conmutacion de ventanas (solo bloques largos)
cfg.usarScfsi   = true;      % comparte factores de escala entre los dos granulos

% --- Adelanto que necesita el modelo psicoacustico (ver psymodel2.m) ---
cfg.delay = 272;

% --- Modelo psicoacustico II (Problema 2); tablas solo para 44.1 kHz ---
if fs == 44100
    tab = fullfile(raiz, 'tablas');
    p   = struct();

    T = load(fullfile(tab, 'psy_largo_44100.txt'));   % 63 particiones (bloque largo)
    p.nl = T(:,1);  p.minval = T(:,2);  p.qthr = T(:,3);  p.norm = T(:,4);  p.bval = T(:,5);

    T = load(fullfile(tab, 'psy_corto_44100.txt'));   % 39 particiones (bloque corto)
    p.ns = T(:,1);  p.qthr_s = T(:,2);  p.norm_s = T(:,3);  p.snr_s = T(:,4);  p.bval_s = T(:,5);

    p.sfbL = load(fullfile(tab, 'sfb_largo_44100.txt'));   % 21 filas: cbw bu bo w1 w2
    p.sfbS = load(fullfile(tab, 'sfb_corto_44100.txt'));   % 12 filas

    assert(numel(p.nl) == 63 && sum(p.nl) == 465, 'Tabla de particiones largas mal transcrita');
    assert(numel(p.ns) == 39 && sum(p.ns) == 109, 'Tabla de particiones cortas mal transcrita');

    % Particion (base 1) a la que pertenece cada linea de la FFT
    p.partL = repelem((1:63).', p.nl);    % lineas 0..464 de la FFT de 1024
    p.partS = repelem((1:39).', p.ns);    % lineas 0..108 de la FFT de 256

    % Funcion de dispersion entre particiones y su normalizacion calculada
    p.s3L = psy_dispersion(p.bval);
    p.s3S = psy_dispersion(p.bval_s);
    p.normCalcL = 1 ./ sum(p.s3L, 2);
    p.normCalcS = 1 ./ sum(p.s3S, 2);

    % Ventanas de Hann
    p.wL = 0.5 * (1 - cos(2*pi*((0:1023).' + 0.5) / 1024));
    p.wS = 0.5 * (1 - cos(2*pi*((0:255).'  + 0.5) / 256));

    p.escala        = 32768;          % las tablas (qthr) suponen PCM de 16 bits
    p.umbralPE      = 1800;           % umbral de conmutacion de la norma
    p.offCortos     = [192 384 576];  % inicio de las 3 FFT cortas dentro de las 1024 muestras
    p.hist          = 176;            % muestras de la trama anterior que usa psymodel2
    p.usarNormTabla = true;           % true: columna norm de la norma; false: 1/sum(s3)
    p.controlPreEco = true;           % comparacion con los dos granulos previos
    cfg.psy = p;
end
end
