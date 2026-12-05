#ifndef EQ_APP_H
#define EQ_APP_H
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"
#include "eq.h"
extern volatile int modo_mon;       /* 1 = monitorear: microfono -> EQ -> altavoz */
extern eq_t eq_live;
extern volatile int eq_activo;      /* 0 = EQ en bypass */
extern QueueHandle_t q_mon;         /* bloques int16 mono ya procesados, del DSP hacia la salida I2S */
void eq_app_iniciar(void);
void eq_mon_bloque(const float *hp, int m);   /* llamado por la tarea del microfono */
int  eq_cmd(const char *linea);               /* 1 si el comando era de este modulo */
#include <stdint.h>
extern volatile int play_activo;
void eq_play_inicio(void);                     /* reproduccion por el EQ: inicio */
void eq_play_i16(const int16_t *s, int n);     /* envia n muestras (bloqueante, marca el ritmo) */
void eq_play_inicio_fs(int fs);                /* igual, pero a fs Hz: reconfigura el I2S1 y recalcula el EQ */
void eq_play_fin(void);
#endif
