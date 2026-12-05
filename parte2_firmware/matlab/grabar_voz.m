% Graba 10 s de voz con el INMP441 del ESP32 y la guarda en datos/voz.wav
% Cerrar antes el monitor de PlatformIO (usa el mismo puerto COM).
puerto = 'COM3';
raiz = fileparts(fileparts(fileparts(mfilename('fullpath'))));
s = p7_abrir(puerto);
disp('Habla normal cerca del microfono durante 10 s. EMPIEZA YA...');
[x, fs] = p7_capturar(s, 10);
clear s;
x = x - mean(x);
x = x / max(abs(x)) * 0.9;
audiowrite(fullfile(raiz,'datos','voz.wav'), x, fs);
fprintf('Listo: datos/voz.wav guardado (%.1f s a %d Hz)\n', numel(x)/fs, fs);
