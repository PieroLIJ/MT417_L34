/* MT417 L3-4 - Problema 10: grabacion.
 * REC n   : n s a /sdcard/REC.WAV  (PCM 16 bit mono, 16 kHz)
 * RECA n  : n s a /sdcard/RECA.WAV (IMA ADPCM, bloques de 256 B)
 * REC5    : 5 s a RAM (int16, 160 kB)  ->  PLAY: EQ en tiempo real + altavoz
 * PLAYSD / PLAYSDA : reproduce REC.WAV / RECA.WAV desde la SD con el EQ
 * RECG g  : ganancia de grabacion
 * Productor (tarea mic, core 1) -> buffer circular 16 kB -> consumidor (tarea cmd) -> SD/RAM. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <stdint.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_timer.h"
#include "esp_heap_caps.h"
#include "rec_app.h"
#include "eq_app.h"
#include "adpcm.h"
#include "sd_app.h"
#include "bench_filtros.h"
#include "cpu_app.h"

#define FS     16000
#define RING   8192                 /* muestras = 16 kB */
#define CHUNK  2048                 /* muestras = 4 kB por fwrite */

#define RING_BIG 32768             /* 64 kB = 2 s: cubre las pausas de hasta ~1 s de la escritura en la SD */
static int16_t ring_est[RING];
static int16_t *ring = ring_est;
static volatile uint32_t ring_n = RING;
static volatile uint32_t wr, rd;
static volatile int rec_on = 0;
static volatile uint32_t sobre = 0, llenado_max = 0;
static volatile int rec_parar = 0, play_parar = 0, ocupado = 0;
volatile uint32_t rec_sobre_total = 0, rec_fallos = 0;
static volatile float rec_gain = 8.0f;
#define RCH 4096                    /* trozo de RAM: 4096 muestras = 8 kB */
#define RMAX 20                     /* 20 trozos = 81920 muestras >= 5 s */
static int16_t *rch[RMAX];
static int rnch = 0;
static int ram_n = 0;

void rec_bloque(const float *hp, int m)
{
    if (!rec_on) return;
    uint32_t libre = ring_n - (wr - rd);
    if (libre < (uint32_t)m) { sobre++; return; }
    for (int i = 0; i < m; i++) {
        float v = hp[i] * rec_gain * 32767.0f;
        if (v > 32767.0f) v = 32767.0f;
        if (v < -32768.0f) v = -32768.0f;
        ring[(wr + (uint32_t)i) % ring_n] = (int16_t)v;
    }
    __sync_synchronize();
    wr += (uint32_t)m;
    uint32_t ll = wr - rd;
    if (ll > llenado_max) llenado_max = ll;
}

static void p32(uint8_t *b, uint32_t v) { b[0] = v; b[1] = v >> 8; b[2] = v >> 16; b[3] = v >> 24; }
static void p16(uint8_t *b, uint32_t v) { b[0] = v; b[1] = v >> 8; }

static void hdr_pcm(FILE *f, uint32_t nbytes)
{
    uint8_t h[44];
    memcpy(h, "RIFF", 4); p32(h + 4, 36 + nbytes); memcpy(h + 8, "WAVEfmt ", 8);
    p32(h + 16, 16); p16(h + 20, 1); p16(h + 22, 1); p32(h + 24, FS); p32(h + 28, FS * 2);
    p16(h + 32, 2); p16(h + 34, 16); memcpy(h + 36, "data", 4); p32(h + 40, nbytes);
    fseek(f, 0, SEEK_SET); fwrite(h, 1, 44, f);
}

static void hdr_adpcm(FILE *f, uint32_t nbytes, uint32_t nmuestras)
{
    uint8_t h[60];
    memcpy(h, "RIFF", 4); p32(h + 4, 52 + nbytes); memcpy(h + 8, "WAVEfmt ", 8);
    p32(h + 16, 20); p16(h + 20, 0x11); p16(h + 22, 1); p32(h + 24, FS);
    p32(h + 28, (uint32_t)((uint64_t)FS * ADPCM_BLOCK_BYTES / ADPCM_SPB));
    p16(h + 32, ADPCM_BLOCK_BYTES); p16(h + 34, 4); p16(h + 36, 2); p16(h + 38, ADPCM_SPB);
    memcpy(h + 40, "fact", 4); p32(h + 44, 4); p32(h + 48, nmuestras);
    memcpy(h + 52, "data", 4); p32(h + 56, nbytes);
    fseek(f, 0, SEEK_SET); fwrite(h, 1, 60, f);
}

static void sacar(int16_t *dst, uint32_t n)       /* n muestras del buffer circular */
{
    for (uint32_t i = 0; i < n; i++) dst[i] = ring[(rd + i) % ring_n];
    __sync_synchronize();
    rd += n;
}

/* modo 0 = WAV PCM, 1 = WAV ADPCM, 2 = RAM */
static void grabar(int modo, int seg)
{
    FILE *f = NULL;
    uint32_t total_b = 0, total_m = 0, nfw = 0;
    int64_t lat_max = 0, lat_sum = 0;
    static int16_t tmp[CHUNK];
    static uint8_t ablk[8 * ADPCM_BLOCK_BYTES];
    int nab = 0;

    silencio_txt = 1;
    if (modo == 2) {
        txt("REC5: heap libre %u B, bloque mayor %u B\r\n", (unsigned)esp_get_free_heap_size(),
            (unsigned)heap_caps_get_largest_free_block(MALLOC_CAP_8BIT));
        while (rnch < RMAX && esp_get_free_heap_size() > 28000) {   /* deja ~20 kB libres */
            rch[rnch] = heap_caps_malloc(RCH * sizeof(int16_t), MALLOC_CAP_8BIT);
            if (!rch[rnch]) break;
            rnch++;
        }
        if (rnch == 0) { txt("REC5: sin memoria\r\n"); silencio_txt = 0; return; }
        txt("REC5: reservados %d trozos de 8 kB = %d kB (%.2f s)\r\n", rnch, rnch * 8, (double)rnch * RCH / FS);
        ram_n = 0;
    } else {
        if (!sd_montar()) { rec_fallos++; silencio_txt = 0; return; }
        f = fopen(modo == 0 ? "/sdcard/REC.WAV" : "/sdcard/RECA.WAV", "wb");
        if (!f) { rec_fallos++; txt("REC: no se pudo crear el archivo\r\n"); silencio_txt = 0; return; }
        if (modo == 0) hdr_pcm(f, 0); else hdr_adpcm(f, 0, 0);
    }
    txt("REC: grabando %d s ... habla ahora\r\n", seg);
    int16_t *grande = NULL;
    if (modo != 2 && (grande = heap_caps_malloc(RING_BIG * sizeof(int16_t), MALLOC_CAP_8BIT)) != NULL) { ring = grande; ring_n = RING_BIG; }
    wr = rd = 0; sobre = 0; llenado_max = 0; rec_parar = 0;
    cpu_snapshot();
    int64_t t0 = esp_timer_get_time();
    rec_on = 1;
    int fin = 0;
    while (1) {
        if (!fin && ((esp_timer_get_time() - t0) >= (int64_t)seg * 1000000 || rec_parar)) { rec_on = 0; fin = 1; }
        uint32_t av = wr - rd;
        int unidad = (modo == 1) ? ADPCM_SPB : CHUNK;
        if (modo == 2) {
            if (av == 0) { if (fin) break; vTaskDelay(1); continue; }
            int cap = rnch * RCH; if (cap > 5 * FS) cap = 5 * FS;
            uint32_t k = av > 256 ? 256 : av;
            if (ram_n + (int)k > cap) k = (uint32_t)(cap - ram_n);
            if (k == 0) { rd = wr; if (fin) break; vTaskDelay(1); continue; }
            sacar(tmp, k);
            for (uint32_t i = 0; i < k; i++) { rch[ram_n / RCH][ram_n % RCH] = tmp[i]; ram_n++; }
            continue;
        }
        if (av < (uint32_t)unidad && !(fin && av > 0)) {
            if (fin) break;
            vTaskDelay(1); continue;
        }
        if (modo == 0) {
            uint32_t k = av > CHUNK ? CHUNK : av;
            sacar(tmp, k);
            int64_t a = esp_timer_get_time();
            fwrite(tmp, 2, k, f);
            int64_t d = esp_timer_get_time() - a;
            if (d > lat_max) lat_max = d;
            lat_sum += d; nfw++; total_b += 2 * k; total_m += k;
        } else {
            uint32_t k = av > (uint32_t)ADPCM_SPB ? (uint32_t)ADPCM_SPB : av;
            memset(tmp, 0, sizeof(int16_t) * ADPCM_SPB);
            sacar(tmp, k);
            adpcm_enc_block(tmp, ablk + nab * ADPCM_BLOCK_BYTES);
            nab++; total_m += ADPCM_SPB;
            if (nab == 8) {
                int64_t a = esp_timer_get_time();
                fwrite(ablk, 1, sizeof(ablk), f);
                int64_t d = esp_timer_get_time() - a;
                if (d > lat_max) lat_max = d;
                lat_sum += d; nfw++; total_b += sizeof(ablk); nab = 0;
            }
        }
    }
    rec_sobre_total += sobre;
    if (modo == 1 && nab > 0) { fwrite(ablk, 1, (size_t)nab * ADPCM_BLOCK_BYTES, f); total_b += (uint32_t)nab * ADPCM_BLOCK_BYTES; }
    if (f) {
        if (modo == 0) hdr_pcm(f, total_b); else hdr_adpcm(f, total_b, total_m);
        fclose(f);
    }
    cpu_reporte(modo == 0 ? "durante REC (WAV)" : modo == 1 ? "durante RECA (ADPCM)" : "durante REC5 (RAM)");
    txt("REC fin: %s, %u muestras (%.2f s), %u bytes escritos\r\n",
        modo == 2 ? "RAM" : (modo == 0 ? "REC.WAV" : "RECA.WAV"),
        (unsigned)(modo == 2 ? (uint32_t)ram_n : total_m), (double)(modo == 2 ? ram_n : (int)total_m) / FS, (unsigned)total_b);
    txt("REC buffer circular: llenado maximo %u B de %u B, bloques perdidos (overrun): %u\r\n",
        (unsigned)(llenado_max * 2), (unsigned)(ring_n * 2), (unsigned)sobre);
    if (grande) { ring = ring_est; ring_n = RING; free(grande); }
    if (nfw) txt("REC fwrite: %u escrituras, media %.2f ms, maxima %.2f ms\r\n", (unsigned)nfw,
                 (double)lat_sum / nfw / 1000.0, (double)lat_max / 1000.0);
    if (modo == 2) txt("REC5 heap libre %u B, bloque mayor %u B\r\n", (unsigned)esp_get_free_heap_size(),
                       (unsigned)heap_caps_get_largest_free_block(MALLOC_CAP_8BIT));
    silencio_txt = 0;
}

static void reproducir_sd(int adpcm)
{
    silencio_txt = 1;
    if (!sd_montar()) { silencio_txt = 0; return; }
    FILE *f = fopen(adpcm ? "/sdcard/RECA.WAV" : "/sdcard/REC.WAV", "rb");
    if (!f) { rec_fallos++; txt("PLAYSD: no existe el archivo, graba primero con REC/RECA\r\n"); silencio_txt = 0; return; }
    fseek(f, adpcm ? 60 : 44, SEEK_SET); play_parar = 0;
    static int16_t pcm[CHUNK];
    static uint8_t blk[ADPCM_BLOCK_BYTES];
    txt("PLAYSD: reproduciendo con EQ ...\r\n");
    eq_play_inicio();
    if (adpcm) {
        while (!play_parar && fread(blk, 1, ADPCM_BLOCK_BYTES, f) == ADPCM_BLOCK_BYTES) { adpcm_dec_block(blk, pcm); eq_play_i16(pcm, ADPCM_SPB); }
    } else {
        size_t k;
        while (!play_parar && (k = fread(pcm, 2, CHUNK, f)) > 0) eq_play_i16(pcm, (int)k);
    }
    eq_play_fin();
    fclose(f);
    txt("PLAYSD fin\r\n");
    silencio_txt = 0;
}

static int w_play, w_adpcm;
static void worker(void *a)
{
    if (w_play) reproducir_sd(w_adpcm); else grabar(w_adpcm ? 1 : 0, 120);
    ocupado = 0; vTaskDelete(NULL);
}
int rec_ocupado(void) { return ocupado; }
void rec_ui_grabar(int adpcm)      { if (ocupado) return; ocupado = 1; w_play = 0; w_adpcm = adpcm; xTaskCreatePinnedToCore(worker, "recw", 6144, NULL, 3, NULL, 0); }
void rec_ui_reproducir(int adpcm)  { if (ocupado) return; ocupado = 1; w_play = 1; w_adpcm = adpcm; xTaskCreatePinnedToCore(worker, "recw", 6144, NULL, 3, NULL, 0); }
void rec_ui_parar(void)            { rec_parar = 1; play_parar = 1; for (int i = 0; i < 300 && ocupado; i++) vTaskDelay(1); }

int rec_cmd(const char *l)
{
    int n; float g;
    if (!strncmp(l, "RECA", 4) && sscanf(l + 4, "%d", &n) == 1 && n >= 1 && n <= 120) { grabar(1, n); return 1; }
    if (!strncmp(l, "REC5", 4)) { grabar(2, 5); return 1; }
    if (!strncmp(l, "RECG", 4) && sscanf(l + 4, "%f", &g) == 1) { rec_gain = g; txt("RECG = %.1f\r\n", g); return 1; }
    if (!strncmp(l, "REC", 3) && sscanf(l + 3, "%d", &n) == 1 && n >= 1 && n <= 120) { grabar(0, n); return 1; }
    if (!strncmp(l, "PLAYSDA", 7)) { reproducir_sd(1); return 1; }
    if (!strncmp(l, "PLAYSD", 6)) { reproducir_sd(0); return 1; }
    if (!strncmp(l, "PLAY", 4)) {
        if (rnch == 0 || ram_n == 0) { txt("PLAY: primero graba con REC5\r\n"); return 1; }
        silencio_txt = 1;
        txt("PLAY: %d muestras por el EQ en tiempo real ...\r\n", ram_n);
        eq_play_inicio();
        for (int p = 0; p < ram_n; p += RCH) eq_play_i16(rch[p / RCH], (ram_n - p) < RCH ? (ram_n - p) : RCH);
        eq_play_fin();
        txt("PLAY fin\r\n");
        silencio_txt = 0;
        return 1;
    }
    return 0;
}
