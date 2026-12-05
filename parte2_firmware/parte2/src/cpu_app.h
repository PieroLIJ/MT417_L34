#ifndef CPU_APP_H
#define CPU_APP_H
void cpu_snapshot(void);                 /* marca el inicio de un intervalo de medida */
void cpu_reporte(const char *etiqueta);  /* imprime carga por nucleo y por tarea desde el ultimo snapshot */
int  cpu_cmd(const char *linea);         /* CPU [segundos] */
#endif
