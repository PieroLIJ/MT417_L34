import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle

fig, ax = plt.subplots(figsize=(14, 9.6))
ax.set_xlim(0, 14); ax.set_ylim(0, 9.6); ax.axis("off")

def box(x, y, w, h, title, fc="#f3f6fb", ec="#33415c"):
    ax.add_patch(Rectangle((x, y), w, h, fc=fc, ec=ec, lw=1.6))
    ax.text(x + w / 2, y + h + 0.12, title, ha="center", va="bottom", fontsize=10.5, weight="bold")

# --- ESP32 en el centro ---
ex, ew = 5.6, 2.8
rowsL = [("GPIO32", 8.6), ("GPIO33", 8.0), ("GPIO35", 7.4),
         ("GPIO27", 6.4), ("GPIO26", 5.8), ("GPIO13", 5.2),
         ("GPIO18", 4.2), ("GPIO19", 3.6), ("GPIO23", 3.0), ("GPIO5", 2.4)]
rowsR = [("GPIO21", 8.6), ("GPIO22", 8.0),
         ("GPIO34", 6.9), ("GPIO36", 6.3), ("GPIO39", 5.7),
         ("GPIO4", 4.6), ("GPIO14", 4.0), ("GPIO0", 3.4),
         ("GPIO25", 2.4)]
box(ex, 1.7, ew, 7.6, "ESP32 DevKit (WROOM-32)", fc="#fdf2e0", ec="#8a5a00")
for n, y in rowsL:
    ax.text(ex + 0.12, y, n, ha="left", va="center", fontsize=9)
    ax.plot([ex - 0.2, ex], [y, y], color="#8a5a00", lw=1.2)
for n, y in rowsR:
    ax.text(ex + ew - 0.12, y, n, ha="right", va="center", fontsize=9)
    ax.plot([ex + ew, ex + ew + 0.2], [y, y], color="#8a5a00", lw=1.2)
ax.text(ex + ew / 2, 1.95, "3V3  ·  5V (USB)  ·  GND", ha="center", fontsize=8.5, color="#555")

def wire_left(y, x_box_right, label):
    ax.plot([x_box_right, ex - 0.2], [y, y], color="#1d4e89", lw=1.4)
    ax.text((x_box_right + ex - 0.2) / 2, y + 0.09, label, ha="center", va="bottom", fontsize=8, color="#1d4e89")

def wire_right(y, x_box_left, label):
    ax.plot([ex + ew + 0.2, x_box_left], [y, y], color="#1d4e89", lw=1.4)
    ax.text((ex + ew + 0.2 + x_box_left) / 2, y + 0.09, label, ha="center", va="bottom", fontsize=8, color="#1d4e89")

# --- Izquierda ---
lx, lw = 0.3, 2.6
box(lx, 6.95, lw, 2.0, "INMP441 (micrófono MEMS, I2S0 RX)")
for (t, y) in zip(["SCK", "WS", "SD"], [8.6, 8.0, 7.4]):
    ax.text(lx + lw - 0.12, y, t, ha="right", va="center", fontsize=9)
ax.text(lx + 0.12, 7.08, "VDD→3V3  GND→GND  L/R→GND", ha="left", fontsize=7.5, color="#555")
for y, l in zip([8.6, 8.0, 7.4], ["BCLK", "WS", "DIN"]): wire_left(y, lx + lw, l)

box(lx, 4.55, lw, 2.25, "MAX98357A (amplificador, I2S1 TX)")
for (t, y) in zip(["BCLK", "LRC", "DIN"], [6.4, 5.8, 5.2]):
    ax.text(lx + lw - 0.12, y, t, ha="right", va="center", fontsize=9)
ax.text(lx + 0.12, 4.68, "VIN→5 V (HW-131)  GND común", ha="left", fontsize=7.5, color="#555")
ax.text(lx + 0.12, 4.85, "OUT+/OUT−→altavoz  GAIN y SD al aire", ha="left", fontsize=7.5, color="#555")
for y, l in zip([6.4, 5.8, 5.2], ["BCLK", "LRC", "DIN"]): wire_left(y, lx + lw, l)

box(lx, 1.9, lw, 2.5, "microSD (SPI)")
for (t, y) in zip(["SCK", "MISO", "MOSI", "CS"], [4.2, 3.6, 3.0, 2.4]):
    ax.text(lx + lw - 0.12, y, t, ha="right", va="center", fontsize=9)
ax.text(lx + 0.12, 2.02, "VCC→3V3  GND→GND", ha="left", fontsize=7.5, color="#555")
for y, l in zip([4.2, 3.6, 3.0, 2.4], ["SCK", "MISO", "MOSI", "CS"]): wire_left(y, lx + lw, l)

# --- Derecha ---
rx, rw = 11.1, 2.6
box(rx, 7.6, rw, 1.35, "OLED 0.96\" (I2C)")
for t, y in zip(["SDA", "SCL"], [8.6, 8.0]):
    ax.text(rx + 0.12, y, t, ha="left", va="center", fontsize=9)
ax.text(rx + rw - 0.1, 7.7, "VCC→3V3 GND", ha="right", fontsize=7.5, color="#555")
for y, l in zip([8.6, 8.0], ["SDA", "SCL"]): wire_right(y, rx, l)

box(rx, 5.2, rw, 2.15, "Potenciómetros (ADC1)")
for t, y in zip(["graves", "medios", "agudos"], [6.9, 6.3, 5.7]):
    ax.text(rx + 0.12, y, "cursor " + t, ha="left", va="center", fontsize=9)
ax.text(rx + rw - 0.1, 5.32, "extremos: 3V3 y GND", ha="right", fontsize=7.5, color="#555")
for y, l in zip([6.9, 6.3, 5.7], ["ADC", "ADC", "ADC"]): wire_right(y, rx, l)

box(rx, 3.0, rw, 1.9, "Pulsadores (a GND)")
for t, y in zip(["modo", "acción", "selección (BOOT)"], [4.6, 4.0, 3.4]):
    ax.text(rx + 0.12, y, t, ha="left", va="center", fontsize=9)
ax.text(rx + rw - 0.1, 3.12, "pull-up interno", ha="right", fontsize=7.5, color="#555")
for y in [4.6, 4.0, 3.4]: wire_right(y, rx, "")

box(rx, 1.75, rw, 1.0, "DAC interno (solo prueba THD)")
ax.text(rx + 0.12, 2.4, "salida 8 bits", ha="left", va="center", fontsize=9)
ax.text(rx + rw - 0.1, 1.85, "→ GPIO34 (temporal)", ha="right", fontsize=7.5, color="#555")
wire_right(2.4, rx, "")

ax.text(7.0, 0.75, "Fuente HW-131 (5 V) alimenta solo el MAX98357A; su GND se une al GND del ESP32. El INMP441, la OLED y los potenciómetros usan 3V3.",
        ha="center", fontsize=9, color="#222")
ax.text(7.0, 0.35, "MT417 L3-4 — Esquema de conexiones del prototipo (protoboard)", ha="center", fontsize=10.5, weight="bold")
fig.savefig("esquematico.pdf", bbox_inches="tight")
fig.savefig("esquematico.png", dpi=110, bbox_inches="tight")
