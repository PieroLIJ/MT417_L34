/* MT417 L3-4 - Problema 8(e): FIR y biquad con la biblioteca esp-dsp.
 *  - bench_ejecutar(): mide ciclos por muestra de dsps_fir_f32_ae32 / _ansi y
 *    dsps_biquad_f32_ae32 / _ansi con el contador de ciclos del procesador.
 *  - bench_barrido(): genera un barrido lineal 0 -> fs/2 (1.02 s), lo filtra con el FIR y el biquad
 *    y envia a la PC la entrada y las dos salidas (float32) para compararlas con MATLAB.
 * Coeficientes: coef_filtros.h (generado por problema8.m). */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <math.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "driver/uart.h"
#include "esp_cpu.h"
#include "sdkconfig.h"
#include "dsps_fir.h"
#include "dsps_biquad.h"
#include "coef_filtros.h"
#include "bench_filtros.h"

#define FS_B      16000
#define BLK       256               /* muestras por bloque */
#define NB_BENCH  16                /* bloques por medicion (4096 muestras) */
#define REPS      8                 /* repeticiones: se toma el minimo */
#define PC_UART_B UART_NUM_0

static float xb[BLK], yb[BLK];
static float fir_coef[FIR_N];
static float fir_delay[FIR_N + 4];
static float bq_coef[5];
static float bq_w[2];
static fir_f32_t fir;
static float fase_chirp = 0.0f;
static portMUX_TYPE mux_b = portMUX_INITIALIZER_UNLOCKED;

static void filtros_iniciar(void)
{
    memcpy(fir_coef, FIR_H, sizeof(fir_coef));
    memcpy(bq_coef, BQ_LP, sizeof(bq_coef));
    memset(fir_delay, 0, sizeof(fir_delay));
    bq_w[0] = bq_w[1] = 0.0f;
    dsps_fir_init_f32(&fir, fir_coef, fir_delay, FIR_N);
}

static void chirp_bloque(float *x, int n0, int ntot)
{
    for (int i = 0; i < BLK; i++) {
        float f = ((float)(n0 + i) / (float)ntot) * (FS_B / 2.0f);   /* 0 -> fs/2 */
        fase_chirp += 2.0f * (float)M_PI * f / FS_B;
        if (fase_chirp > 2.0f * (float)M_PI) fase_chirp -= 2.0f * (float)M_PI;
        x[i] = 0.5f * sinf(fase_chirp);
    }
}

static void paso(int tipo)
{
    switch (tipo) {
    case 0: dsps_fir_f32_ae32(&fir, xb, yb, BLK); break;
    case 1: dsps_fir_f32_ansi(&fir, xb, yb, BLK); break;
    case 2: dsps_biquad_f32_ae32(xb, yb, BLK, bq_coef, bq_w); break;
    default: dsps_biquad_f32_ansi(xb, yb, BLK, bq_coef, bq_w); break;
    }
}

void bench_ejecutar(void)
{
    static const char *nombre[4] = { "FIR ae32", "FIR ANSI", "Biquad ae32", "Biquad ANSI" };
    const double f_cpu = CONFIG_ESP_DEFAULT_CPU_FREQ_MHZ * 1e6;
    silencio_txt = 1;
    vTaskDelay(pdMS_TO_TICKS(600));                  /* deja terminar la linea del microfono */
    filtros_iniciar();
    fase_chirp = 0.0f;
    chirp_bloque(xb, 0, 4 * BLK);

    txt("\r\nBENCH: %d coeficientes FIR, 1 biquad, CPU %d MHz, fs = %d Hz\r\n",
        FIR_N, CONFIG_ESP_DEFAULT_CPU_FREQ_MHZ, FS_B);
    for (int t = 0; t < 4; t++) {
        uint32_t mejor = 0xFFFFFFFFu;
        for (int r = 0; r < REPS; r++) {
            filtros_iniciar();
            portENTER_CRITICAL(&mux_b);              /* sin interrupciones durante la medicion */
            uint32_t c0 = esp_cpu_get_cycle_count();
            for (int b = 0; b < NB_BENCH; b++) paso(t);
            uint32_t c1 = esp_cpu_get_cycle_count();
            portEXIT_CRITICAL(&mux_b);
            uint32_t dc = c1 - c0;
            if (dc < mejor) mejor = dc;
        }
        double cps = (double)mejor / (NB_BENCH * BLK);
        txt("BENCH %-12s %8.1f ciclos/muestra  %7.3f us/muestra  %5.2f %% de CPU a %d Hz\r\n",
            nombre[t], cps, cps / f_cpu * 1e6, cps * FS_B / f_cpu * 100.0, FS_B);
    }
    txt("BENCH fin\r\n");
    silencio_txt = 0;
}

void bench_barrido(void)
{
    static float x_[BLK], yf[BLK], yq[BLK];
    const uint32_t N = 16384, fs = FS_B, blk = BLK;
    silencio_txt = 1;
    vTaskDelay(pdMS_TO_TICKS(600));
    filtros_iniciar();
    fase_chirp = 0.0f;

    uart_write_bytes(PC_UART_B, "MT418", 5);
    uart_write_bytes(PC_UART_B, (const char *)&fs, 4);
    uart_write_bytes(PC_UART_B, (const char *)&N, 4);
    uart_write_bytes(PC_UART_B, (const char *)&blk, 4);
    for (uint32_t n0 = 0; n0 < N; n0 += BLK) {
        chirp_bloque(x_, (int)n0, (int)N);
        memcpy(xb, x_, sizeof(xb));
        dsps_fir_f32_ae32(&fir, xb, yf, BLK);
        dsps_biquad_f32_ae32(xb, yq, BLK, bq_coef, bq_w);
        uart_write_bytes(PC_UART_B, (const char *)x_, sizeof(x_));
        uart_write_bytes(PC_UART_B, (const char *)yf, sizeof(yf));
        uart_write_bytes(PC_UART_B, (const char *)yq, sizeof(yq));
    }
    uart_wait_tx_done(PC_UART_B, pdMS_TO_TICKS(3000));
    silencio_txt = 0;
}
