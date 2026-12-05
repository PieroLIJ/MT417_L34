/* MT417 L3-4 - Problema 10(c): IMA ADPCM (4 bits/muestra) en C sin bibliotecas.
 * Bloque de 256 bytes: cabecera de 4 bytes (muestra inicial int16 LE, indice del paso, 0) y 252 bytes de
 * codigos (2 por byte, primero el nibble bajo). Solo operaciones enteras. */
#include <stdio.h>
#include <string.h>
#include <math.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "driver/uart.h"
#include "esp_cpu.h"
#include "sdkconfig.h"
#include "adpcm.h"
#include "bench_filtros.h"

static const int8_t IDX_TAB[8] = { -1, -1, -1, -1, 2, 4, 6, 8 };
static const int16_t STEP_TAB[89] = {
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97,
    107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796,
    876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428,
    4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350,
    22385, 24623, 27086, 29794, 32767 };

static inline int clamp16(int v) { return v > 32767 ? 32767 : (v < -32768 ? -32768 : v); }

void adpcm_enc_block(const int16_t *pcm, uint8_t *out)
{
    int pred = pcm[0], idx = 0;
    out[0] = (uint8_t)(pred & 0xFF);
    out[1] = (uint8_t)((pred >> 8) & 0xFF);
    out[2] = 0;                       /* indice inicial = 0 */
    out[3] = 0;
    for (int n = 1; n < ADPCM_SPB; n++) {
        int diff = pcm[n] - pred, sgn = 0;
        if (diff < 0) { sgn = 8; diff = -diff; }
        int step = STEP_TAB[idx], code = 0, vp = step >> 3;
        if (diff >= step) { code |= 4; diff -= step; vp += step; }
        step >>= 1;
        if (diff >= step) { code |= 2; diff -= step; vp += step; }
        step >>= 1;
        if (diff >= step) { code |= 1; vp += step; }
        pred = clamp16(sgn ? pred - vp : pred + vp);
        code |= sgn;
        idx += IDX_TAB[code & 7];
        if (idx < 0) idx = 0;
        if (idx > 88) idx = 88;
        int k = n - 1;                /* posicion del codigo: 0,1,2,... */
        if ((k & 1) == 0) out[4 + (k >> 1)] = (uint8_t)code;
        else              out[4 + (k >> 1)] |= (uint8_t)(code << 4);
    }
}

void adpcm_dec_block(const uint8_t *in, int16_t *pcm)
{
    int pred = (int16_t)(in[0] | (in[1] << 8)), idx = in[2];
    if (idx > 88) idx = 88;
    pcm[0] = (int16_t)pred;
    for (int n = 1; n < ADPCM_SPB; n++) {
        int k = n - 1;
        int code = (k & 1) ? (in[4 + (k >> 1)] >> 4) : (in[4 + (k >> 1)] & 0x0F);
        int step = STEP_TAB[idx], vp = step >> 3;
        if (code & 4) vp += step;
        if (code & 2) vp += step >> 1;
        if (code & 1) vp += step >> 2;
        pred = clamp16((code & 8) ? pred - vp : pred + vp);
        idx += IDX_TAB[code & 7];
        if (idx < 0) idx = 0;
        if (idx > 88) idx = 88;
        pcm[n] = (int16_t)pred;
    }
}

/* ---------- prueba en el ESP32 ---------- */
#define NB 8
static int16_t xs_[NB * ADPCM_SPB];
static int16_t ys_[NB * ADPCM_SPB];
static uint8_t cod_[NB * ADPCM_BLOCK_BYTES];

void adpcm_prueba(void)
{
    silencio_txt = 1;
    vTaskDelay(pdMS_TO_TICKS(600));
    /* senal de prueba entera, reproducible en MATLAB: diente de sierra + ruido xorshift32 */
    uint32_t s = 2463534242u;
    for (int n = 0; n < NB * ADPCM_SPB; n++) {
        s ^= s << 13; s ^= s >> 17; s ^= s << 5;
        int saw = (int)((n * 37) % 2001) - 1000;
        int noi = (int)((s >> 24) & 0xFF) - 128;
        xs_[n] = (int16_t)(saw * 20 + noi * 4);
    }
    uint32_t me = 0xFFFFFFFFu, md = 0xFFFFFFFFu;
    for (int r = 0; r < 8; r++) {
        portDISABLE_INTERRUPTS();
        uint32_t c0 = esp_cpu_get_cycle_count();
        for (int b = 0; b < NB; b++) adpcm_enc_block(xs_ + b * ADPCM_SPB, cod_ + b * ADPCM_BLOCK_BYTES);
        uint32_t c1 = esp_cpu_get_cycle_count();
        for (int b = 0; b < NB; b++) adpcm_dec_block(cod_ + b * ADPCM_BLOCK_BYTES, ys_ + b * ADPCM_SPB);
        uint32_t c2 = esp_cpu_get_cycle_count();
        portENABLE_INTERRUPTS();
        if (c1 - c0 < me) me = c1 - c0;
        if (c2 - c1 < md) md = c2 - c1;
    }
    double ns = (double)(NB * ADPCM_SPB);
    double fcpu = CONFIG_ESP_DEFAULT_CPU_FREQ_MHZ * 1e6;
    double e2 = 0, s2 = 0;
    for (int n = 0; n < NB * ADPCM_SPB; n++) { double d = (double)xs_[n] - ys_[n]; e2 += d * d; s2 += (double)xs_[n] * xs_[n]; }
    txt("\r\nADPCMB: %d bloques de %d bytes, %d muestras por bloque\r\n", NB, ADPCM_BLOCK_BYTES, ADPCM_SPB);
    txt("ADPCMB codificar  %7.1f ciclos/muestra  %6.3f us/muestra\r\n", (double)me / ns, (double)me / ns / fcpu * 1e6);
    txt("ADPCMB decodificar %6.1f ciclos/muestra  %6.3f us/muestra\r\n", (double)md / ns, (double)md / ns / fcpu * 1e6);
    txt("ADPCMB SNR (ESP32, esta senal) = %.2f dB\r\n", 10.0 * log10(s2 / (e2 + 1e-9)));
    txt("ADPCMB listo\r\n");
    uint32_t nb = (uint32_t)sizeof cod_;
    uart_write_bytes(UART_NUM_0, "MT420", 5);
    uart_write_bytes(UART_NUM_0, (const char *)&nb, 4);
    uart_write_bytes(UART_NUM_0, (const char *)cod_, sizeof cod_);
    uart_wait_tx_done(UART_NUM_0, pdMS_TO_TICKS(2000));
    silencio_txt = 0;
}
