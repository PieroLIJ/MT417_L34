#ifndef DWT_H
#define DWT_H
void dwt_bloque(const float *hp, int m);   /* llamado por la tarea del microfono (core 1) */
int  dwt_cmd(const char *linea);           /* 1 si el comando era de este modulo */
#endif
