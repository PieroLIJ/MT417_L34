#ifndef OLED_H
#define OLED_H
int  oled_init(void);                                   /* 1 = pantalla encontrada (0x3C o 0x3D) */
void oled_clear(void);
void oled_text(int x, int y, const char *s, int escala);/* fuente 5x7, escala 1 o 2, solo mayusculas */
void oled_fill(int x, int y, int w, int h);
void oled_flush(void);
void oled_columna(int off);                             /* 0 = SSD1306, 2 = SH1106 */
#endif
