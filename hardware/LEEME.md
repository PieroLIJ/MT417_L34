# Hardware

- `esquematico.pdf` / `.png`: esquema de conexiones del prototipo (se genera con `esquematico.py`).
- `montaje.jpg`: foto del montaje en protoboard.
- `lista_materiales.csv`: componentes, referencias y costos referenciales (S/).

El prototipo es de protoboard; no se diseno PCB ni gabinete (bonificacion no realizada).
Pines: INMP441 SCK/WS/SD = GPIO 32/33/35; MAX98357A BCLK/LRC/DIN = 27/26/13 (VIN 5 V, GAIN y SD al aire);
microSD SCK/MISO/MOSI/CS = 18/19/23/5 (3,3 V); OLED SDA/SCL = 21/22; potenciometros = 34/36/39; pulsadores = 4/14/0.
