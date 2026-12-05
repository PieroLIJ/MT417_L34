#ifndef EQ_H
#define EQ_H
#include <stdint.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

#define EQ_BLK 256

typedef struct { float coef[3][5]; float pre; } eq_bank_t;   /* [b0 b1 b2 a1 a2] x3 y preatenuacion lineal */

typedef struct {
    eq_bank_t bank[2];          /* banco activo + banco inactivo (doble banco) */
    volatile int active;
    volatile int pend;          /* 1 = hay un banco nuevo listo para conmutar */
    float w[3][2];              /* estados de las 3 secciones (forma directa II) */
    float pre_cur;
    float fs;
    float gdb[3];
    float tmp[EQ_BLK];
    uint32_t clips;
    portMUX_TYPE mux;
} eq_t;

void  eq_init(eq_t *e, float fs);
float eq_f_agudos(float fs);                    /* frecuencia del high-shelf segun fs */
void  eq_set(eq_t *e, const float gdb[3]);      /* calcula coeficientes en el banco inactivo */
void  eq_process(eq_t *e, const float *x, float *y, int n);   /* n <= EQ_BLK */
#endif
