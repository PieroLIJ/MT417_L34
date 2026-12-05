/* MT417 L3-4 - Problema 12(b): latencia de la cadena Monitorear medida con un clic.
 * El DSP entrega un clic de 16 ms (2 kHz, 0.95 de escala) a la cola de salida en t0; el altavoz lo emite; el microfono lo recoge y la tarea
 * de captura lo detecta en t1 (instante de la muestra = retorno de i2s_channel_read - muestras restantes del bloque).
 * t1 - t0 = cola + DMA de salida + I2S/altavoz + camino acustico (~0.3 ms por 10 cm). Acerca el microfono al altavoz. */
#include <stdio.h>
#include <string.h>
#include <math.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_timer.h"
#include "esp_cpu.h"
#include "sdkconfig.h"
#include "lat.h"
#include "eq_app.h"
#include "bench_filtros.h"

extern int tx_dma_frames;
volatile int lat_activo = 0;
static volatile int lat_pend = 0, armado = 0, base_on = 0;
static volatile int64_t t0 = 0, t_det = 0;
static volatile float umbral = 1e9f, base_max = 0, pico_vent = 0;

void lat_llenar(int16_t *q)
{
    memset(q, 0, 256 * sizeof(int16_t));
    if (lat_pend) {
        for (int i = 0; i < 256; i++) q[i] = (int16_t)(0.95f * 32767.0f * (i < 224 ? 1.0f : (255 - i) / 31.0f) * cosf(2.0f * (float)M_PI * 2000.0f * i / 16000.0f));
        lat_pend = 0; t0 = esp_timer_get_time();
    }
}

void lat_mic(const float *hp, int m, int64_t tret)
{
    if (base_on) { for (int i = 0; i < m; i++) if (fabsf(hp[i]) > base_max) base_max = fabsf(hp[i]); }
    if (!armado) return;
    for (int i = 0; i < m; i++) if (fabsf(hp[i]) > pico_vent) pico_vent = fabsf(hp[i]);
    for (int i = 0; i < m; i++)
        if (fabsf(hp[i]) > umbral) { t_det = tret - (int64_t)(m - i) * 1000000 / 16000; armado = 0; return; }
}

static void medir(void)
{
    silencio_txt = 1;
    int prev = modo_mon; float lat[10]; int n = 0;
    /* tiempo de proceso del EQ para un bloque de 256 muestras */
    static float x[EQ_BLK], y[EQ_BLK]; uint32_t mn = 0xFFFFFFFF;
    for (int i = 0; i < EQ_BLK; i++) x[i] = 0.1f * sinf(0.1f * (float)i);
    for (int r = 0; r < 50; r++) { uint32_t c0 = esp_cpu_get_cycle_count(); eq_process(&eq_live, x, y, EQ_BLK); uint32_t c1 = esp_cpu_get_cycle_count(); if (c1 - c0 < mn) mn = c1 - c0; }
    xQueueReset(q_mon); lat_activo = 1; modo_mon = 1;
    vTaskDelay(pdMS_TO_TICKS(500));
    base_max = 0; base_on = 1; vTaskDelay(pdMS_TO_TICKS(500)); base_on = 0;
    umbral = base_max * 2.5f; if (umbral < 0.003f) umbral = 0.003f;
    txt("LAT: DMA de salida %d muestras (%.1f ms), bloque 256 (%.1f ms), ruido de fondo pico %.4f, umbral %.4f\r\n",
        tx_dma_frames, 1000.0 * tx_dma_frames / 16000.0, 16.0, (double)base_max, (double)umbral);
    for (int k = 0; k < 10; k++) {
        vTaskDelay(pdMS_TO_TICKS(400));
        pico_vent = 0; armado = 1; lat_pend = 1;
        for (int w = 0; w < 80 && armado; w++) vTaskDelay(1);
        if (armado) { armado = 0; txt("LAT %2d: sin deteccion, el microfono solo alcanzo pico %.4f (umbral %.4f): acercalo al altavoz\r\n", k + 1, (double)pico_vent, (double)umbral); continue; }
        lat[n] = (float)(t_det - t0) / 1000.0f; txt("LAT %2d: %.1f ms\r\n", k + 1, (double)lat[n]); n++;
    }
    lat_activo = 0; modo_mon = prev;
    if (n > 0) {
        float s = 0, mi = lat[0], ma = lat[0];
        for (int i = 0; i < n; i++) { s += lat[i]; if (lat[i] < mi) mi = lat[i]; if (lat[i] > ma) ma = lat[i]; }
        txt("LAT: cola+DMA de salida+acustica: media %.1f ms (min %.1f, max %.1f), %d de 10 detecciones\r\n", (double)(s / n), (double)mi, (double)ma, n);
    }
    txt("LAT: EQ de un bloque de 256 muestras: %u ciclos = %.0f us (%.1f %% del periodo de 16 ms)\r\n", (unsigned)mn,
        (double)mn / CONFIG_ESP_DEFAULT_CPU_FREQ_MHZ, 100.0 * mn / (CONFIG_ESP_DEFAULT_CPU_FREQ_MHZ * 16000.0));
    txt("LAT: latencia total estimada = media medida + 8 ms (espera media de un bloque de entrada; 16 ms en el peor caso) + EQ\r\n");
    silencio_txt = 0;
}

int lat_cmd(const char *l)
{
    if (!strncmp(l, "LAT", 3)) { medir(); return 1; }
    return 0;
}
