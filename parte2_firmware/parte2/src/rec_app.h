#ifndef REC_APP_H
#define REC_APP_H
void rec_bloque(const float *hp, int m);   /* llamado por la tarea del microfono (core 1) */
int  rec_cmd(const char *linea);           /* 1 si el comando era de este modulo */
int  rec_ocupado(void);                   /* 1 = grabando o reproduciendo (tarea de fondo) */
void rec_ui_grabar(int adpcm);
void rec_ui_reproducir(int adpcm);
void rec_ui_parar(void);
#include <stdint.h>
extern volatile uint32_t rec_sobre_total, rec_fallos;   /* acumulados: bloques perdidos y fallos de SD */
#endif
