/* MT417 L3-4 - Problema 12: interfaz (OLED + 3 pulsadores) y maquina de estados.
 * Pulsadores: MODO = GPIO4, ACCION = GPIO14, SELECCION = GPIO0 (BOOT), todos a GND con pull-up interno.
 * Estados: REPOSO -> MONITOR -> GRABAR -> REPRODUCIR -> REPOSO (MODO)
 * ACCION : MONITOR silencia/activa | GRABAR inicia/detiene | REPRODUCIR inicia/detiene
 * SELECCION: pulsacion corta = EQ on/off, larga (0.6 s) = formato WAV/ADPCM */
#include <stdio.h>
#include <string.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "driver/gpio.h"
#include "esp_timer.h"
#include "ui_app.h"
#include "oled.h"
#include "eq_app.h"
#include "rec_app.h"
#include "bench_filtros.h"
#include "esp_system.h"

enum { M_REPOSO, M_MON, M_REC, M_PLAY, M_N };
static const char *NOM[M_N] = { "REPOSO", "MONITOR", "GRABAR", "REPRODUCIR" };
static volatile int modo = M_REPOSO, fmt = 0, pantalla = 0;
static int64_t t_ini = 0;
static const int PIN[3] = { 4, 14, 0 };

static void salir(int m) { if (m == M_MON) modo_mon = 0; if (m == M_REC || m == M_PLAY) { rec_ui_parar(); } }
static void entrar(int m) { if (m == M_MON) modo_mon = 1; }

static void dibujar(void)
{
    char b[24]; oled_clear();
    oled_text(0, 0, NOM[modo], 2);
    snprintf(b, sizeof b, "EQ:%s  FMT:%s", eq_activo ? "ON" : "OFF", fmt ? "ADPCM" : "WAV");
    oled_text(0, 20, b, 1);
    snprintf(b, sizeof b, "G%+.1f M%+.1f A%+.1f", (double)eq_live.gdb[0], (double)eq_live.gdb[1], (double)eq_live.gdb[2]);
    oled_text(0, 32, b, 1);
    if (rec_ocupado()) {
        int s = (int)((esp_timer_get_time() - t_ini) / 1000000);
        snprintf(b, sizeof b, "%s %02d:%02d", modo == M_REC ? "REC" : "PLAY", s / 60, s % 60);
        oled_text(0, 44, b, 1);
        if ((s & 1) == 0) oled_fill(120, 46, 6, 6);
    } else if (modo == M_MON) oled_text(0, 44, modo_mon ? "MIC -> ALTAVOZ" : "SILENCIADO", 1);
    else oled_text(0, 44, "LISTO", 1);
    oled_text(0, 56, "MODO   ACC   SEL", 1);
    oled_flush();
}

static void tarea_ui(void *arg)
{
    for (int i = 0; i < 3; i++) { gpio_config_t g = { .pin_bit_mask = 1ULL << PIN[i], .mode = GPIO_MODE_INPUT, .pull_up_en = GPIO_PULLUP_ENABLE }; gpio_config(&g); }
    int est[3] = { 0, 0, 0 }, cnt[3] = { 0, 0, 0 }, t[3] = { 0, 0, 0 }, largo = 0, tick = 0;
    while (1) {
        vTaskDelay(1);                                   /* 10 ms */
        for (int i = 0; i < 3; i++) {
            int p = (gpio_get_level(PIN[i]) == 0);
            if (p != est[i]) { if (++cnt[i] >= 3) { est[i] = p; cnt[i] = 0; t[i] = 0;
                if (p) {                                 /* flanco de pulsacion */
                    if (i == 0) { salir(modo); modo = (modo + 1) % M_N; entrar(modo); txt("UI: modo %s\r\n", NOM[modo]); }
                    else if (i == 1) {
                        if (modo == M_MON) { modo_mon = !modo_mon; txt("UI: monitor %s\r\n", modo_mon ? "ON" : "OFF"); }
                        else if (modo == M_REC || modo == M_PLAY) {
                            if (rec_ocupado()) { rec_ui_parar(); txt("UI: detenido\r\n"); }
                            else { t_ini = esp_timer_get_time(); if (modo == M_REC) rec_ui_grabar(fmt); else rec_ui_reproducir(fmt); txt("UI: inicio\r\n"); }
                        }
                    } else largo = 0;
                } else if (i == 2 && !largo) { eq_activo = !eq_activo; txt("UI: EQ %s\r\n", eq_activo ? "ON" : "OFF"); }
            } } else cnt[i] = 0;
            if (est[i] && ++t[i] == 60 && i == 2) { fmt = !fmt; largo = 1; txt("UI: formato %s\r\n", fmt ? "ADPCM" : "WAV"); }
        }
        if (pantalla && ++tick >= 20) { tick = 0; dibujar(); }
    }
}

/* ---- prueba de resistencia: alterna MONITOR, GRABAR y REPRODUCIR (WAV y ADPCM) durante 30 min ---- */
static volatile int stress_on = 0;
static int64_t s_t0;
static void s_reporte(int ciclo, int fin)
{
    txt("STRESS %s: t = %d s, ciclos completos %d, bloques perdidos %u, fallos SD %u, heap libre %u B (minimo historico %u B)\r\n",
        fin ? "FIN" : "estado", (int)((esp_timer_get_time() - s_t0) / 1000000), ciclo, (unsigned)rec_sobre_total, (unsigned)rec_fallos,
        (unsigned)esp_get_free_heap_size(), (unsigned)esp_get_minimum_free_heap_size());
}
static void s_esperar(int seg, int ciclo)
{
    static int64_t ult = 0;
    for (int i = 0; i < seg && stress_on; i++) {
        vTaskDelay(pdMS_TO_TICKS(1000));
        if (esp_timer_get_time() - ult >= 60000000LL) { ult = esp_timer_get_time(); s_reporte(ciclo, 0); }
    }
}
static void tarea_stress(void *a)
{
    int ciclo = 0; s_t0 = esp_timer_get_time(); rec_sobre_total = 0; rec_fallos = 0;
    txt("STRESS: inicio, 30 min, ciclo = MONITOR 20 s, GRABAR WAV 20 s, REPRODUCIR 20 s, GRABAR ADPCM 20 s, REPRODUCIR 20 s\r\n");
    while (stress_on && (esp_timer_get_time() - s_t0) < 1800LL * 1000000) {
        for (int f = 0; f < 5 && stress_on; f++) {
            salir(modo);
            if (f == 0)      { modo = M_MON;  entrar(modo); }
            else if (f == 1) { modo = M_REC;  fmt = 0; rec_ui_grabar(0); }
            else if (f == 2) { modo = M_PLAY; fmt = 0; rec_ui_reproducir(0); }
            else if (f == 3) { modo = M_REC;  fmt = 1; rec_ui_grabar(1); }
            else             { modo = M_PLAY; fmt = 1; rec_ui_reproducir(1); }
            s_esperar(20, ciclo);
        }
        ciclo++;
    }
    salir(modo); modo = M_REPOSO; stress_on = 0;
    s_reporte(ciclo, 1);
    vTaskDelete(NULL);
}

void ui_iniciar(void)
{
    pantalla = oled_init();
    txt("UI: OLED %s\r\n", pantalla ? "encontrada" : "NO encontrada (revisa SDA 21, SCL 22, 3V3, GND)");
    xTaskCreatePinnedToCore(tarea_ui, "ui", 5120, NULL, 3, NULL, 0);
}

int ui_cmd(const char *l)
{
    if (!strncmp(l, "STRESS 0", 8)) { stress_on = 0; return 1; }
    if (!strncmp(l, "STRESS", 6)) { if (!stress_on) { stress_on = 1; xTaskCreatePinnedToCore(tarea_stress, "stress", 4096, NULL, 2, NULL, 0); } return 1; }
    if (!strncmp(l, "OLEDSH", 6)) { oled_columna(2); txt("OLED: modo SH1106 (columna +2)\r\n"); return 1; }
    if (!strncmp(l, "OLED", 4)) {
        if (!pantalla) pantalla = oled_init();
        if (!pantalla) { txt("OLED: no responde. Revisa SDA->D21, SCL->D22, VCC 3V3, GND.\r\n"); return 1; }
        oled_clear(); oled_text(0, 0, "MT417 L3-4", 2); oled_text(0, 24, "OLED OK 128X64", 1);
        oled_text(0, 40, "ABCDEFGHIJKLM 0123456789", 1); oled_flush(); txt("OLED: texto de prueba enviado\r\n"); return 1;
    }
    return 0;
}
