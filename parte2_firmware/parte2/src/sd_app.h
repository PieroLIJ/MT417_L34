#ifndef SD_APP_H
#define SD_APP_H
void sd_info(void);       /* comando SD: monta la tarjeta y muestra capacidad y espacio libre */
void sd_ls(void);         /* comando SDLS: lista la raiz */
void sd_prueba(void);     /* comando SDTEST: latencia de escritura 60 s a la tasa de grabacion + velocidad */
int  sd_montar(void);     /* monta /sdcard (1 = OK) */
#endif
