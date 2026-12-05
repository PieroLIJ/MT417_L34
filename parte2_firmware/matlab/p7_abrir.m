function s = p7_abrir(puerto)
% P7_ABRIR  Abre el puerto serie del ESP32 a 921600 baudios.
%   s = p7_abrir('COM3')
% Cierre antes el monitor serie de PlatformIO (un solo programa puede usar el puerto).
% Al abrir el puerto, muchas placas ESP32 se reinician: se espera a que arranque.
if nargin < 1 || isempty(puerto), puerto = 'COM3'; end
s = serialport(puerto, 921600, 'Timeout', 15);
try
    setDTR(s, false);      % R2019b-R2022b
    setRTS(s, false);
catch
    try
        configureDTR(s, false);   % R2023a o posterior
        configureRTS(s, false);
    catch
    end
end
fprintf('Puerto %s abierto. Esperando el arranque del ESP32...\n', puerto);
pause(2.5);
flush(s);
end
