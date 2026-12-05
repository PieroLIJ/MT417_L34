function prueba_escucha()
% PRUEBA_ESCUCHA  Prueba de escucha tipo MUSHRA simplificada (Problema 6d).
%   Antes hay que ejecutar problema6, que genera los estimulos en /datos/escucha/estimulos.
%   Cada oyente ejecuta este programa una vez. Para cada senal escucha la REFERENCIA y varias
%   muestras en orden aleatorio (entre ellas van escondidas la propia referencia y un ancla
%   filtrada a 3.5 kHz) y pone a cada una una nota de 0 a 100 segun cuanto se parece a la referencia.
%   Las notas se guardan en /datos/escucha/respuestas/<oyente>_<fecha>.csv
raiz  = fileparts(mfilename('fullpath'));
dEst  = fullfile(raiz, '..', 'datos', 'escucha', 'estimulos');
dResp = fullfile(raiz, '..', 'datos', 'escucha', 'respuestas');
assert(exist(dEst, 'dir') == 7, 'No hay estimulos: ejecute primero problema6.');
if ~exist(dResp, 'dir'), mkdir(dResp); end

r = inputdlg({'Nombre o iniciales del oyente (solo letras):'}, 'Prueba de escucha', 1, {''});
if isempty(r), return; end
oyente = regexprep(r{1}, '[^A-Za-z]', '');
if isempty(oyente), oyente = 'oyente'; end

d = dir(dEst);
senales = {d([d.isdir] & ~startsWith({d.name}, '.')).name};
% El tono puro no entra en la prueba: es molesto de oir y su ancla (paso-bajo de 3.5 kHz)
% es identica a la referencia, porque un tono de 1 kHz pasa intacto por ese filtro.
senales = senales(~strcmp(senales, 'tono'));
rng('shuffle');
senales = senales(randperm(numel(senales)));

filas = {};
for s = 1:numel(senales)
    [cond, notas, ok] = una_senal(fullfile(dEst, senales{s}), s, numel(senales));
    if ~ok
        warndlg('Prueba cancelada: no se guardo nada.', 'Prueba de escucha');
        return;
    end
    for q = 1:numel(cond)
        filas(end+1, :) = {oyente, senales{s}, cond{q}, notas(q)}; %#ok<AGROW>
    end
end

arch = fullfile(dResp, sprintf('%s_%s.csv', oyente, datestr(now, 'yyyymmdd_HHMMSS')));
fid  = fopen(arch, 'w');
fprintf(fid, 'oyente,senal,condicion,nota\n');
for q = 1:size(filas, 1)
    fprintf(fid, '%s,%s,%s,%d\n', filas{q, 1}, filas{q, 2}, filas{q, 3}, round(filas{q, 4}));
end
fclose(fid);
msgbox(sprintf('Gracias. Respuestas guardadas en:\n%s', arch), 'Prueba de escucha');
end

% -------------------------------------------------------------------------
function [cond, notas, ok] = una_senal(carpeta, numero, total)
% Ventana de una senal: boton de referencia y, por cada muestra, boton y deslizador.
a    = dir(fullfile(carpeta, '*.wav'));
cond = erase({a.name}, '.wav');
assert(any(strcmp(cond, 'referencia')), 'Falta referencia.wav en %s', carpeta);
orden = randperm(numel(cond));                 % orden aleatorio y oculto
cond  = cond(orden);
n     = numel(cond);

[yr, fs] = audioread(fullfile(carpeta, 'referencia.wav'));
rep = cell(n + 1, 1);
rep{1} = audioplayer(yr, fs);
for q = 1:n
    y = audioread(fullfile(carpeta, [cond{q} '.wav']));
    rep{q + 1} = audioplayer(y, fs);
end

alto = 150 + 48*n;
fig  = figure('Name', sprintf('Prueba de escucha: senal %d de %d', numero, total), 'NumberTitle', 'off', ...
              'MenuBar', 'none', 'ToolBar', 'none', 'Resize', 'off', 'Position', [200 120 760 alto], ...
              'CloseRequestFcn', @cerrar);
uicontrol(fig, 'Style', 'text', 'Position', [20 alto-62 720 52], 'HorizontalAlignment', 'left', 'FontSize', 10, ...
    'String', ['Escuche la REFERENCIA y luego cada muestra, las veces que quiera. Ponga a cada muestra una nota ' ...
               'de 0 a 100 segun cuanto se parece a la referencia: 0-20 malo, 20-40 pobre, 40-60 regular, ' ...
               '60-80 bueno, 80-100 excelente. Una de las muestras es identica a la referencia.']);
uicontrol(fig, 'Style', 'pushbutton', 'String', 'REFERENCIA', 'FontWeight', 'bold', 'FontSize', 11, ...
          'Position', [20 alto-108 150 36], 'Callback', @(~, ~) tocar(1));
uicontrol(fig, 'Style', 'pushbutton', 'String', 'Detener', 'Position', [190 alto-108 100 36], 'Callback', @(~, ~) parar());

des = gobjects(n, 1);   txt = gobjects(n, 1);
for q = 1:n
    yq = alto - 120 - 48*q;
    uicontrol(fig, 'Style', 'pushbutton', 'String', sprintf('Muestra %d', q), 'FontSize', 10, ...
              'Position', [20 yq 150 34], 'Callback', @(~, ~) tocar(q + 1));
    des(q) = uicontrol(fig, 'Style', 'slider', 'Min', 0, 'Max', 100, 'Value', 50, 'SliderStep', [0.01 0.10], ...
              'Position', [190 yq+6 470 22], 'Callback', @(src, ~) mover(src, q));
    txt(q) = uicontrol(fig, 'Style', 'text', 'String', '50', 'FontSize', 11, 'FontWeight', 'bold', ...
              'Position', [675 yq+4 60 24]);
end
if numero < total, etq = 'Siguiente senal >>'; else, etq = 'Terminar y guardar'; end
uicontrol(fig, 'Style', 'pushbutton', 'String', etq, 'FontWeight', 'bold', 'FontSize', 11, ...
          'Position', [540 14 200 38], 'Callback', @(~, ~) terminar());

ok    = false;
notas = 50 * ones(1, n);
uiwait(fig);
parar();
if ishandle(fig), delete(fig); end

    function tocar(k)
        parar();
        play(rep{k});
    end
    function parar()
        for j = 1:numel(rep)
            if isplaying(rep{j}), stop(rep{j}); end
        end
    end
    function mover(src, k)
        set(txt(k), 'String', sprintf('%d', round(get(src, 'Value'))));
    end
    function terminar()
        for j = 1:n
            notas(j) = round(get(des(j), 'Value'));
        end
        ok = true;
        uiresume(fig);
    end
    function cerrar(~, ~)
        uiresume(fig);
    end
end
