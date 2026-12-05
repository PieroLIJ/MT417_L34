/* MT417 L3-4 - Problema 11(e): distorsion armonica total (THD), THD+N y SNR de un tono de 1 kHz.
 * THD MAX : tono por el MAX98357A (16 bits) y captura con el INMP441 a distancia fija (EQ en bypass).
 * THD DAC : tono por el DAC interno de 8 bits (GPIO25) medido por lazo electrico con el ADC1 (cable de GPIO25 a la entrada
 *           del potenciometro de graves, como en ADCCAL; no hay amplificador analogico para escucharlo con el microfono).
 * Metodo: ventana de Hann + Goertzel en los armonicos h*f0 (+-3 bines) y potencia total por Parseval.
 *   THD = sqrt(sum P_h) / sqrt(P_1);  THD+N = sqrt(P_total - P_1) / sqrt(P_1);  SNR = P_1 / (P_total - P_1 - sum P_h). */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <math.h>
#include <stdint.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_timer.h"
#include "driver/dac_oneshot.h"
#include "thd_app.h"
#include "eq_app.h"
#include "bench_filtros.h"

extern void player_tono(int fs, float seg, float amp);   /* player.c */
extern int  adc_pot_raw(int k);                           /* eq_app.c */

#define NMIC 8000          /* 0.5 s a 16 kHz: 1 kHz cae exactamente en el bin 500 */
#define NADC 10000         /* 1 s a 10 kHz: 1 kHz cae exactamente en el bin 1000 */

static float *cap = NULL;
static volatile int cap_n = 0, cap_skip = 0, cap_on = 0;

void thd_bloque(const float *hp, int m)
{
    if (!cap_on) return;
    if (cap_skip > 0) { cap_skip--; return; }                       /* deja que el tono se estabilice */
    for (int i = 0; i < m && cap_n < NMIC; i++) cap[cap_n++] = hp[i];
    if (cap_n >= NMIC) cap_on = 0;
}

static double goertzel_pot(const float *x, int N, int k)
{
    double w = 2.0 * M_PI * k / N, c = 2.0 * cos(w), s1 = 0, s2 = 0;
    for (int n = 0; n < N; n++) { double s = x[n] + c * s1 - s2; s2 = s1; s1 = s; }
    return s1 * s1 + s2 * s2 - c * s1 * s2;
}

typedef struct { double P1, Ph[8], ptot, A; int nh; } esp_t;

static void espectro(float *x, int N, int fs, int f0, int nh, esp_t *e)
{
    double med = 0; for (int n = 0; n < N; n++) med += x[n]; med /= N;
    double sw2 = 0, ptot = 0;
    for (int n = 0; n < N; n++) {
        double w = 0.5 - 0.5 * cos(2.0 * M_PI * n / N);
        x[n] = (float)((x[n] - med) * w); sw2 += w * w; ptot += (double)x[n] * x[n];
    }
    int k0 = (int)lround((double)f0 * N / fs);
    e->nh = nh; e->ptot = ptot;
    for (int h = 1; h <= nh; h++) {
        double P = 0;
        for (int d = -3; d <= 3; d++) P += 2.0 * goertzel_pot(x, N, h * k0 + d) / N;
        if (h == 1) e->P1 = P; else e->Ph[h] = P;
    }
    e->A = sqrt(2.0 * e->P1 / sw2);
}

/* Informe: ruido = potencia que NO es tono ni armonicos. Con 'rf' (medida en silencio, mismas condiciones) se resta la potencia de
 * ruido en cada armonico, porque el microfono y el cuarto aportan ruido en esos bines y falsean el THD. */
static void informar(const esp_t *e, const esp_t *rf, double ref_amp, const char *tag)
{
    double Ph = 0, Phc = 0; char lin[240]; int L = 0;
    for (int h = 2; h <= e->nh; h++) {
        double ph = e->Ph[h], pc = ph - (rf ? rf->Ph[h] : 0); if (pc < 0) pc = 0;
        Ph += ph; Phc += pc;
        L += snprintf(lin + L, sizeof lin - (size_t)L, " h%d %.1f dB,", h, 10 * log10((pc + 1e-30) / e->P1));
    }
    double Pn = e->ptot - e->P1 - Ph; if (Pn < 1e-30) Pn = 1e-30;
    txt("THD %s: fundamental %.1f dBFS (amplitud %.4g), potencia total sin el tono %.1f dB respecto al tono\r\n", tag, 20 * log10(e->A / ref_amp + 1e-30), e->A, 10 * log10(Pn / e->P1));
    if (rf) txt("THD %s: ruido en silencio %.1f dB respecto al tono (potencia total %.1f dB)\r\n", tag, 10 * log10(rf->ptot / e->P1), 10 * log10(rf->ptot / e->P1));
    txt("THD %s: armonicos (menos el ruido en silencio):%s\r\n", tag, lin);
    txt("THD %s: THD bruto = %.3f %% | THD corregido por ruido = %.3f %% (%.1f dB) | SNR = %.1f dB\r\n", tag,
        100.0 * sqrt(Ph / e->P1), 100.0 * sqrt(Phc / e->P1), 10 * log10(Phc / e->P1 + 1e-30), 10 * log10(e->P1 / Pn));
}

static int captura(int skip)
{
    cap_n = 0; cap_skip = skip; cap_on = 1;
    for (int i = 0; i < 400 && cap_on; i++) vTaskDelay(1);
    return cap_n >= NMIC;
}

static void thd_max(void)
{
    cap = malloc(NMIC * sizeof(float));
    if (!cap) { txt("THD: sin memoria\r\n"); return; }
    silencio_txt = 1; int prev = eq_activo; eq_activo = 0;
    txt("THD MAX: 1) medir el ruido en silencio (0.5 s), 2) tono de 1 kHz; micrófono fijo, no hables ni muevas nada\r\n");
    static esp_t rf, e;
    int ok0 = captura(20);
    if (ok0) espectro(cap, NMIC, 16000, 1000, 7, &rf);
    cap_n = 0; cap_skip = 62; cap_on = 1;                           /* ~1 s de espera, luego 0.5 s de captura */
    player_tono(16000, 2.5f, 0.5f);
    cap_on = 0; eq_activo = prev;
    if (cap_n < NMIC || !ok0) txt("THD MAX: captura incompleta\r\n");
    else { espectro(cap, NMIC, 16000, 1000, 7, &e); informar(&e, &rf, 1.0, "MAX+mic"); }
    free(cap); cap = NULL; silencio_txt = 0;
}

static void thd_dac(void)
{
    float *x = malloc(NADC * sizeof(float));
    if (!x) { txt("THD: sin memoria\r\n"); return; }
    silencio_txt = 1;
    dac_oneshot_handle_t d; dac_oneshot_config_t c = { .chan_id = DAC_CHAN_0 };   /* GPIO25 */
    if (dac_oneshot_new_channel(&c, &d) != ESP_OK) { txt("THD DAC: no se pudo abrir el DAC\r\n"); free(x); silencio_txt = 0; return; }
    uint8_t code[10];
    for (int j = 0; j < 10; j++) code[j] = (uint8_t)lround(128.0 + 100.0 * sin(2.0 * M_PI * j / 10.0));   /* 1 kHz a 10 kHz, amplitud 100 de 127 */
    txt("THD DAC: 1 kHz, 8 bits, amplitud 100/127; cable de GPIO25 a la entrada del ADC (potenciometro de graves)\r\n");
    vTaskDelay(pdMS_TO_TICKS(300));
    UBaseType_t prio = uxTaskPriorityGet(NULL);
    vTaskPrioritySet(NULL, configMAX_PRIORITIES - 2);             /* muestreo uniforme: nadie interrumpe la tarea */
    int64_t t0 = esp_timer_get_time() + 5000; int lentas = 0; int64_t tmax = 0;
    for (int n = -300; n < NADC; n++) {
        int64_t tn = t0 + (int64_t)(n + 300) * 100;                // 100 us = 10 kHz
        while (esp_timer_get_time() < tn) { }
        int64_t a = esp_timer_get_time();
        int v = adc_pot_raw(0);                                    // lee lo que puso el DAC en la muestra anterior
        dac_oneshot_output_voltage(d, code[(n + 300) % 10]);
        int64_t dt = esp_timer_get_time() - a; if (dt > tmax) tmax = dt; if (dt > 100) lentas++;
        if (n >= 0) x[n] = (float)v;
    }
    vTaskPrioritySet(NULL, prio);
    dac_oneshot_output_voltage(d, 0); dac_oneshot_del_channel(d);
    txt("THD DAC: lectura+escritura max %lld us, muestras lentas %d (si no es 0 la medida es poco fiable)\r\n", (long long)tmax, lentas);
    static esp_t ed; espectro(x, NADC, 10000, 1000, 4, &ed); informar(&ed, NULL, 2048.0, "DAC+ADC");
    txt("THD DAC: SNR teorica de cuantizacion 8 bits con amplitud 100: %.1f dB\r\n", 20 * log10(100.0 * sqrt(6.0)));
    free(x); silencio_txt = 0;
}

int thd_cmd(const char *l)
{
    if (strncmp(l, "THD ", 4)) return 0;
    if (!strncmp(l + 4, "MAX", 3)) thd_max();
    else if (!strncmp(l + 4, "DAC", 3)) thd_dac();
    else txt("THD: usa THD MAX o THD DAC\r\n");
    return 1;
}
