#ifndef ADPCM_H
#define ADPCM_H
#include <stdint.h>
#define ADPCM_BLOCK_BYTES 256                                   /* nBlockAlign */
#define ADPCM_SPB (((ADPCM_BLOCK_BYTES - 4) * 2) + 1)           /* muestras por bloque = 505 */

/* Codifica ADPCM_SPB muestras (la primera va en la cabecera) en un bloque de 256 bytes (IMA ADPCM, mono). */
void adpcm_enc_block(const int16_t *pcm, uint8_t *out);
/* Decodifica un bloque de 256 bytes en ADPCM_SPB muestras. */
void adpcm_dec_block(const uint8_t *in, int16_t *pcm);
void adpcm_prueba(void);        /* comando ADPCMB: banco de ciclos + datos para comparar con MATLAB */
#endif
