#ifndef LAT_H
#define LAT_H
#include <stdint.h>
extern volatile int lat_activo;
void lat_llenar(int16_t *q);                         /* bloque de salida del modo prueba (silencio o clic) */
void lat_mic(const float *hp, int m, int64_t tret);  /* detector en la tarea del microfono */
int  lat_cmd(const char *linea);                     /* LAT */
#endif
