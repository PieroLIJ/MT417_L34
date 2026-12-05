#ifndef THD_APP_H
#define THD_APP_H
void thd_bloque(const float *hp, int m);   /* tarea del microfono: captura el tono de prueba */
int  thd_cmd(const char *linea);           /* THD MAX | THD DAC */
#endif
