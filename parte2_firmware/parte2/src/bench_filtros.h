#ifndef BENCH_FILTROS_H
#define BENCH_FILTROS_H

void txt(const char *fmt, ...);        /* definida en main.c: texto por el puerto serie */
extern volatile int silencio_txt;      /* 1 = la tarea del microfono no imprime */

void bench_ejecutar(void);             /* comando "BENCH": ciclos por muestra, esp-dsp ae32 vs ANSI */
void bench_barrido(void);              /* comando "SWP": barrido digital filtrado, enviado a MATLAB */

#endif
