/* MT417 L3-4 - Problema 9: modo Monitorear, potenciometros (ADC1), prueba con ruido y caracterizacion del ADC.
 * Comandos: EQG g1 g2 g3 | POTS 0/1 | MON 0/1 | MONG g | EQN g1 g2 g3 | ADC | ADCLIM lo hi | ADCCAL */
#include <stdio.h>
#include <string.h>
#include <math.h>
#include <stdint.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "driver/uart.h"
#include "esp_adc/adc_oneshot.h"
#include "driver/dac_oneshot.h"
#include "eq.h"
#include "eq_app.h"
#include "bench_filtros.h"
#include "adpcm.h"
#include "sd_app.h"
#include "rec_app.h"
#include "dwt.h"
#include "ui_app.h"
#include "lat.h"
#include "esp_timer.h"
#include "cpu_app.h"
#include "player.h"
#include "thd_app.h"

#define FS_EQ 16000

eq_t eq_live;
volatile int modo_mon = 0;
QueueHandle_t q_mon;
static volatile float mon_gain = 6.0f;
static volatile float mon_hpf = 150.0f;   /* pasa-altos del monitor (Hz): quita soplidos y rumor grave del microfono */
static volatile float gate_db = -47.0f;   /* umbral de la compuerta de ruido (dBFS); <= -120 la desactiva */
static volatile float vol_out  = 0.20f;   /* volumen de salida (limita los picos de corriente del amplificador) */
static volatile int pots_on = 0;
volatile int play_activo = 0;
volatile int eq_activo = 1;
static int modo_prev = 0;
static eq_t eq_pl;                      /* EQ de la reproduccion cuando fs != 16 kHz */
static eq_t *eq_cur = &eq_live;
static int fade_in = 0;
volatile uint32_t pl_clip = 0, pl_proc_us = 0, pl_wait_us = 0, pl_blocks = 0, pl_proc_max = 0;
extern void tx_set_fs(uint32_t fs, int big);
extern void rx_pausar(int p);       /* main.c: apaga el reloj del microfono */     /* main.c */
static volatile float adc_lo = 12.0f, adc_hi = 3340.0f;
static adc_oneshot_unit_handle_t adc;
static const adc_channel_t CH[3] = { ADC_CHANNEL_6, ADC_CHANNEL_0, ADC_CHANNEL_3 };   /* GPIO34, 36, 39 */

void eq_mon_bloque(const float *hp, int m)
{
    if (lat_activo) { static int16_t ql[EQ_BLK]; lat_llenar(ql); xQueueSend(q_mon, ql, 0); return; }
    if (play_activo) return;
    static float x[EQ_BLK], y[EQ_BLK];
    static int16_t q[EQ_BLK];
    /* Compuerta de ruido: abre rapido, mantiene ~130 ms y cierra suave */
    static float gate_g = 0.0f; static int hold = 0;
    float en = 0.0f;
    static float hf[EQ_BLK], hx1 = 0.0f, hy1 = 0.0f;
    const float Rh = 1.0f - 6.2831853f * mon_hpf / (float)FS_EQ;
    for (int i = 0; i < m; i++) { float xx = hp[i]; float yy = xx - hx1 + Rh * hy1; hx1 = xx; hy1 = yy; hf[i] = yy; }
    for (int i = 0; i < m; i++) en += hf[i] * hf[i];
    float rms = sqrtf(en / (float)(m > 0 ? m : 1));
    float thr = powf(10.0f, gate_db / 20.0f) / 1.41421356f;
    if (gate_db <= -120.0f || rms > thr) hold = 8; else if (hold > 0) hold--;
    float obj = (hold > 0) ? 1.0f : 0.0f;
    float g0 = gate_g;
    gate_g += (obj - gate_g) * ((obj > gate_g) ? 0.6f : 0.12f);
    for (int i = 0; i < EQ_BLK; i++)
        x[i] = (i < m) ? hf[i] * mon_gain * (g0 + (gate_g - g0) * (float)(i + 1) / (float)EQ_BLK) : 0.0f;
    if (eq_activo) eq_process(&eq_live, x, y, EQ_BLK); else memcpy(y, x, sizeof(y));
    for (int i = 0; i < EQ_BLK; i++) { float v = y[i] * vol_out * 32767.0f; if (v > 32767.0f) v = 32767.0f; else if (v < -32768.0f) v = -32768.0f; q[i] = (int16_t)v; }
    xQueueSend(q_mon, q, 0);
}

static int16_t pend[EQ_BLK]; static int npend = 0;
static void enviar_bloque(void)
{
    static float x[EQ_BLK], y[EQ_BLK]; static int16_t q[EQ_BLK];
    int64_t a = esp_timer_get_time();
    for (int i = 0; i < EQ_BLK; i++) x[i] = (i < npend) ? (float)pend[i] / 32768.0f : 0.0f;
    if (eq_cur != &eq_live && memcmp(eq_cur->gdb, eq_live.gdb, sizeof eq_live.gdb)) eq_set(eq_cur, eq_live.gdb);   /* las perillas siguen valiendo */
    if (eq_activo) eq_process(eq_cur, x, y, EQ_BLK); else memcpy(y, x, sizeof(y));
    if (fade_in) { for (int i = 0; i < EQ_BLK; i++) y[i] *= (float)i / (float)EQ_BLK; fade_in = 0; }
    for (int i = 0; i < EQ_BLK; i++) {              /* saturar: sin esto un pico > 1.0 da la vuelta (wrap) y suena como chasquido */
        float v = y[i] * vol_out * 32767.0f;
        if (v > 32767.0f) { v = 32767.0f; pl_clip++; } else if (v < -32768.0f) { v = -32768.0f; pl_clip++; }
        q[i] = (int16_t)v;
    }
    int64_t b = esp_timer_get_time();
    xQueueSend(q_mon, q, portMAX_DELAY);
    int64_t c = esp_timer_get_time();
    pl_proc_us += (uint32_t)(b - a); pl_wait_us += (uint32_t)(c - b); pl_blocks++;
    if ((uint32_t)(b - a) > pl_proc_max) pl_proc_max = (uint32_t)(b - a);
    npend = 0;
}
void eq_play_inicio(void)
{
    modo_prev = modo_mon; npend = 0;
    xQueueReset(q_mon);
    play_activo = 1; modo_mon = 1;
}
void eq_play_inicio_fs(int fs)
{
    eq_play_inicio();
    if (fs != FS_EQ) rx_pausar(1);      /* a 16 kHz el reloj del micro esta relacionado y no interfiere */
    if (fs != FS_EQ) { eq_init(&eq_pl, (float)fs); eq_set(&eq_pl, eq_live.gdb); eq_cur = &eq_pl; } else eq_cur = &eq_live;
    tx_set_fs((uint32_t)fs, 1);
    fade_in = 1; pl_clip = 0; pl_proc_us = 0; pl_wait_us = 0; pl_blocks = 0; pl_proc_max = 0;
}
void eq_play_i16(const int16_t *s, int n)
{
    for (int i = 0; i < n; i++) { pend[npend++] = s[i]; if (npend == EQ_BLK) enviar_bloque(); }
}
void eq_play_fin(void)
{
    if (npend > 0) enviar_bloque();
    while (uxQueueMessagesWaiting(q_mon) > 0) vTaskDelay(pdMS_TO_TICKS(10));
    vTaskDelay(pdMS_TO_TICKS(150));
    tx_set_fs(FS_EQ, 0); eq_cur = &eq_live;
    rx_pausar(0);
    play_activo = 0; modo_mon = modo_prev;
}

static int leer_adc(int k, int n)
{
    int s = 0, r = 0;
    for (int j = 0; j < n; j++) { adc_oneshot_read(adc, CH[k], &r); s += r; }
    return s / n;
}

int adc_pot_raw(int k) { return leer_adc(k, 1); }     /* para thd_app.c */

static void tarea_pots(void *a)
{
    float filt[3] = { 0 }, last[3] = { 99, 99, 99 };
    int ini = 0;
    while (1) {
        vTaskDelay(pdMS_TO_TICKS(20));
        if (!pots_on) { ini = 0; continue; }
        float g[3]; int cambio = 0;
        for (int k = 0; k < 3; k++) {
            float raw = (float)leer_adc(k, 16);
            filt[k] = ini ? filt[k] + 0.25f * (raw - filt[k]) : raw;          /* filtro exponencial */
            float u = (filt[k] - adc_lo) / (adc_hi - adc_lo);
            if (u < 0) u = 0;
            if (u > 1) u = 1;
            float gd = roundf((-12.0f + 24.0f * u) * 4.0f) / 4.0f;           /* pasos de 0.25 dB */
            if (fabsf(gd) < 0.75f) gd = 0.0f;                                 /* tope central en 0 dB */
            g[k] = gd;
            if (fabsf(gd - last[k]) > 0.01f) cambio = 1;
        }
        ini = 1;
        if (cambio) { eq_set(&eq_live, g); memcpy(last, g, sizeof g); }
    }
}

static void eq_ruido(const float g[3])
{
    static eq_t t;
    static float x[EQ_BLK], y[EQ_BLK];
    const uint32_t N = 32768, fs = FS_EQ, blk = EQ_BLK;
    silencio_txt = 1;
    vTaskDelay(pdMS_TO_TICKS(600));
    eq_init(&t, (float)FS_EQ);
    eq_set(&t, g);
    t.pre_cur = t.bank[t.active ^ 1].pre;
    float pre = t.pre_cur;
    uint32_t s = 2463534242u;
    uart_write_bytes(UART_NUM_0, "MT419", 5);
    uart_write_bytes(UART_NUM_0, (const char *)&fs, 4);
    uart_write_bytes(UART_NUM_0, (const char *)&N, 4);
    uart_write_bytes(UART_NUM_0, (const char *)&blk, 4);
    uart_write_bytes(UART_NUM_0, (const char *)&pre, 4);
    for (uint32_t n0 = 0; n0 < N; n0 += EQ_BLK) {
        for (int i = 0; i < EQ_BLK; i++) {                   /* ruido blanco uniforme +-0.3 (xorshift32) */
            s ^= s << 13; s ^= s >> 17; s ^= s << 5;
            x[i] = 0.3f * ((float)(s >> 8) / 8388608.0f - 1.0f);
        }
        eq_process(&t, x, y, EQ_BLK);
        uart_write_bytes(UART_NUM_0, (const char *)x, sizeof x);
        uart_write_bytes(UART_NUM_0, (const char *)y, sizeof y);
    }
    uart_wait_tx_done(UART_NUM_0, pdMS_TO_TICKS(4000));
    silencio_txt = 0;
}

static void adc_cal(void)
{
    silencio_txt = 1;
    vTaskDelay(pdMS_TO_TICKS(600));
    dac_oneshot_handle_t d;
    dac_oneshot_config_t c = { .chan_id = DAC_CHAN_0 };      /* GPIO25 */
    dac_oneshot_new_channel(&c, &d);
    for (int code = 0; code < 256; code++) {
        dac_oneshot_output_voltage(d, (uint8_t)code);
        vTaskDelay(pdMS_TO_TICKS(5));
        txt("ADC %d %.2f\r\n", code, (double)leer_adc(0, 64));
    }
    dac_oneshot_output_voltage(d, 0);
    dac_oneshot_del_channel(d);
    txt("ADCCAL fin\r\n");
    silencio_txt = 0;
}

int eq_cmd(const char *l)
{
    float a, b, c;
    if (sscanf(l, "EQG %f %f %f", &a, &b, &c) == 3) {
        float g[3] = { a, b, c };
        pots_on = 0; eq_set(&eq_live, g);
        txt("EQ graves %.1f  medios %.1f  agudos %.1f dB\r\n", (double)a, (double)b, (double)c);
        return 1;
    }
    if (sscanf(l, "EQN %f %f %f", &a, &b, &c) == 3) { float g[3] = { a, b, c }; eq_ruido(g); return 1; }
    if (sscanf(l, "ADCLIM %f %f", &a, &b) == 2) { adc_lo = a; adc_hi = b; return 1; }
    if (sscanf(l, "MONG %f", &a) == 1) { mon_gain = a; return 1; }
    if (sscanf(l, "HPF %f", &a) == 1 && a >= 0.0f && a < 1000.0f) { mon_hpf = a; return 1; }
    if (sscanf(l, "GATE %f", &a) == 1) { gate_db = a; return 1; }
    if (sscanf(l, "VOL %f", &a) == 1) { if (a < 0) a = 0; if (a > 1) a = 1; vol_out = a; return 1; }
    if (rec_cmd(l)) return 1;
    if (dwt_cmd(l)) return 1;
    if (ui_cmd(l)) return 1;
    if (lat_cmd(l)) return 1;
    if (cpu_cmd(l)) return 1;
    if (thd_cmd(l)) return 1;
    if (player_cmd(l)) return 1;
    if (!strncmp(l, "SDTEST", 6)) { sd_prueba(); return 1; }
    if (!strncmp(l, "SDLS", 4)) { sd_ls(); return 1; }
    if (!strncmp(l, "SD", 2)) { sd_info(); return 1; }
    if (!strncmp(l, "ADPCMB", 6)) { adpcm_prueba(); return 1; }
    if (!strncmp(l, "EQ 0", 4)) { eq_activo = 0; txt("EQ bypass\r\n"); return 1; }
    if (!strncmp(l, "EQ 1", 4)) { eq_activo = 1; txt("EQ activo\r\n"); return 1; }
    if (!strncmp(l, "POTS 1", 6)) { pots_on = 1; return 1; }
    if (!strncmp(l, "POTS 0", 6)) { pots_on = 0; return 1; }
    if (!strncmp(l, "MON 1", 5))  { modo_mon = 1; return 1; }
    if (!strncmp(l, "MON 0", 5))  { modo_mon = 0; return 1; }
    if (!strncmp(l, "ADCCAL", 6)) { adc_cal(); return 1; }
    if (!strncmp(l, "ADC", 3)) {
        txt("ADC raw: graves %d  medios %d  agudos %d\r\n", leer_adc(0, 64), leer_adc(1, 64), leer_adc(2, 64));
        return 1;
    }
    return 0;
}

void eq_app_iniciar(void)
{
    q_mon = xQueueCreate(6, EQ_BLK * sizeof(int16_t));
    eq_init(&eq_live, (float)FS_EQ);
    { float g0[3] = { -6.0f, 0.0f, 0.0f }; eq_set(&eq_live, g0); }   /* graves -6 dB: menos rumor en Monitorear */
    adc_oneshot_unit_init_cfg_t u = { .unit_id = ADC_UNIT_1 };
    ESP_ERROR_CHECK(adc_oneshot_new_unit(&u, &adc));
    adc_oneshot_chan_cfg_t cc = { .atten = ADC_ATTEN_DB_12, .bitwidth = ADC_BITWIDTH_DEFAULT };
    for (int k = 0; k < 3; k++) ESP_ERROR_CHECK(adc_oneshot_config_channel(adc, CH[k], &cc));
    xTaskCreatePinnedToCore(tarea_pots, "pots", 4096, NULL, 3, NULL, 0);
}
