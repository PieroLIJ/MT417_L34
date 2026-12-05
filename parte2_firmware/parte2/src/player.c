/* MT417 L3-4 - Problema 11: reproductor MP3 (Helix, punto fijo) desde la microSD, con mezcla a mono + EQ en tiempo real
 * y reconfiguracion del I2S1 a la frecuencia de cada archivo.
 * MP3 nombre.mp3 : reproduce /sdcard/nombre.mp3 y al final imprime tiempos por trama, carga de CPU y subdesbordamientos
 * MP3STOP        : detiene
 * FSDEMO         : tono de 1 kHz a 16, 44.1, 22.05, 8 y 16 kHz seguidos (escucha si hay clics al cambiar fs)
 * TONE1K MAX     : tono de 1 kHz por el MAX98357A (EQ en bypass) para medir distorsion con el microfono */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <math.h>
#include <stdint.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_timer.h"
#include "mp3dec.h"
#include "player.h"
#include "eq_app.h"
#include "sd_app.h"
#include "cpu_app.h"
#include "bench_filtros.h"
#include "driver/uart.h"

extern volatile uint32_t pl_clip, pl_proc_us, pl_wait_us, pl_blocks, pl_proc_max;   /* eq_app.c */
extern volatile uint32_t out_underrun;                                    /* main.c */
extern int tx_dma_frames;

#define RB 4096
static volatile int mp3_stop = 0, mp3_busy = 0;
static char mp3_nombre[48];

static void mp3_task(void *arg)
{
    mp3_busy = 1; mp3_stop = 0; silencio_txt = 1;
    char path[64]; snprintf(path, sizeof path, "/sdcard/%s", mp3_nombre);
    FILE *f = NULL; HMP3Decoder dec = NULL; uint8_t *rb = NULL; short *pcm = NULL; int16_t *mono = NULL;
    if (!sd_montar()) goto fin;
    f = fopen(path, "rb");
    if (!f) { txt("MP3: no existe %s (usa SDLS para ver los nombres)\r\n", path); goto fin; }
    dec = MP3InitDecoder(); rb = malloc(RB); pcm = malloc(1152 * 2 * sizeof(short)); mono = malloc(1152 * sizeof(int16_t));
    if (!dec || !rb || !pcm || !mono) { txt("MP3: sin memoria (decodificador %p, buffers %p %p %p)\r\n", dec, rb, pcm, mono); goto fin; }

    uint8_t h[10];                                           /* salta la etiqueta ID3v2 si existe */
    if (fread(h, 1, 10, f) == 10 && !memcmp(h, "ID3", 3))
        fseek(f, 10 + (((h[6] & 0x7F) << 21) | ((h[7] & 0x7F) << 14) | ((h[8] & 0x7F) << 7) | (h[9] & 0x7F)), SEEK_SET);
    else fseek(f, 0, SEEK_SET);

    uint8_t *rp = rb; int have = 0, eof = 0, started = 0, fs = 0, nch = 0, kbps = 0;
    uint32_t frames = 0, errs = 0, under0 = out_underrun;
    int64_t t_dec = 0, t_dec_max = 0, t_call = 0, t_sd = 0, t_sd_max = 0, t_frame_us_sum = 0; uint32_t n_sd = 0;
    double dur_trama_ms = 0, peor = 0;
    MP3FrameInfo fi;

    while (!mp3_stop) {
        if (have < 2048 && !eof) {
            memmove(rb, rp, (size_t)have); rp = rb;
            int64_t a = esp_timer_get_time();
            size_t n = fread(rb + have, 1, RB - (size_t)have, f);
            int64_t d = esp_timer_get_time() - a; t_sd += d; n_sd++; if (d > t_sd_max) t_sd_max = d;
            if (n == 0) eof = 1; else have += (int)n;
        }
        if (have <= 0) break;
        int off = MP3FindSyncWord(rp, have);
        if (off < 0) { have = 0; if (eof) break; continue; }
        rp += off; have -= off;
        int64_t a = esp_timer_get_time();
        int err = MP3Decode(dec, &rp, &have, pcm, 0);
        int64_t d = esp_timer_get_time() - a;
        if (err != ERR_MP3_NONE) {
            if (err == ERR_MP3_INDATA_UNDERFLOW || err == ERR_MP3_MAINDATA_UNDERFLOW) { if (eof) break; continue; }
            errs++; if (have > 0) { rp++; have--; }
            continue;
        }
        MP3GetLastFrameInfo(dec, &fi);
        if (!started) {
            started = 1; fs = fi.samprate; nch = fi.nChans; kbps = fi.bitrate;
            eq_play_inicio_fs(fs); cpu_snapshot();
        }
        int ns = fi.outputSamps / (nch > 0 ? nch : 1);
        if (ns > 1152) ns = 1152;
        int64_t c0 = esp_timer_get_time(); uint32_t w0 = pl_wait_us;
        if (nch == 2) for (int i = 0; i < ns; i++) mono[i] = (int16_t)(((int)pcm[2 * i] + (int)pcm[2 * i + 1]) >> 1);   /* mezcla a mono */
        else memcpy(mono, pcm, (size_t)ns * sizeof(int16_t));
        eq_play_i16(mono, ns);                              /* EQ + cola hacia el I2S (puede esperar) */
        int64_t dc = esp_timer_get_time() - c0 - (int64_t)(pl_wait_us - w0);
        t_dec += d; if (d > t_dec_max) t_dec_max = d;
        t_call += dc; frames++;
        dur_trama_ms = 1000.0 * ns / fs; t_frame_us_sum += (int64_t)(1e6 * ns / fs);
        double carga = 100.0 * (double)(d + dc) / (1000.0 * dur_trama_ms); if (carga > peor) peor = carga;
    }
    if (started) {
        eq_play_fin();
        double nf = frames ? frames : 1, dur = frames * dur_trama_ms / 1000.0;
        cpu_reporte("durante la cancion");
        txt("MP3 %s: %d Hz, %d canal(es), %d kbit/s, %u tramas (%.1f s), errores de decodificacion %u\r\n", mp3_nombre, fs, nch, kbps, (unsigned)frames, dur, (unsigned)errs);
        txt("MP3 decodificacion por trama: media %.2f ms, maxima %.2f ms (la trama dura %.2f ms): carga media %.1f %%\r\n",
            t_dec / nf / 1000.0, t_dec_max / 1000.0, dur_trama_ms, 100.0 * (t_dec / nf) / (1000.0 * dur_trama_ms));
        txt("MP3 mezcla mono + EQ por trama: media %.2f ms (%.1f %%); por bloque de 256: media %.0f us, maxima %u us\r\n",
            t_call / nf / 1000.0, 100.0 * (t_call / nf) / (1000.0 * dur_trama_ms), pl_blocks ? (double)pl_proc_us / pl_blocks : 0.0, (unsigned)pl_proc_max);
        txt("MP3 carga total del nucleo del reproductor (decodificar + procesar): media %.1f %%, peor trama %.1f %%\r\n",
            100.0 * ((t_dec + t_call) / nf) / (1000.0 * dur_trama_ms), peor);
        txt("MP3 lectura SD: %u lecturas, media %.2f ms, maxima %.2f ms\r\n", (unsigned)n_sd, n_sd ? t_sd / (double)n_sd / 1000.0 : 0.0, t_sd_max / 1000.0);
        txt("MP3 muestras saturadas (clipping) tras EQ y volumen: %u\r\n", (unsigned)pl_clip);
    txt("MP3 subdesbordamientos de salida (cola vacia): %u | DMA de salida %d muestras = %.1f ms | cola 6 x 256 = %.1f ms a %d Hz\r\n",
            (unsigned)(out_underrun - under0), tx_dma_frames, 1000.0 * tx_dma_frames / fs, 1000.0 * 1536 / fs, fs);
    }
fin:
    if (f) fclose(f);
    if (dec) MP3FreeDecoder(dec);
    free(rb); free(pcm); free(mono);
    silencio_txt = 0; mp3_busy = 0; vTaskDelete(NULL);
}

static void tono_seg(int fs, float seg, float amp)
{
    eq_play_inicio_fs(fs);
    int n = (int)(seg * fs), nf = (int)(0.02f * fs); static int16_t b[256]; float ph = 0, dph = 2.0f * (float)M_PI * 1000.0f / fs;
    for (int i = 0; i < n; i += 256) {
        int k = (n - i < 256) ? n - i : 256;
        for (int j = 0; j < k; j++) {
            int idx = i + j; float env = 1.0f;
            if (idx < nf) env = (float)idx / nf; else if (idx > n - nf) env = (float)(n - idx) / nf;
            b[j] = (int16_t)(amp * 32767.0f * env * sinf(ph)); ph += dph; if (ph > 2.0f * (float)M_PI) ph -= 2.0f * (float)M_PI;
        }
        eq_play_i16(b, k);
    }
    eq_play_fin();
}

/* RX nombre bytes : recibe un archivo por el cable USB y lo guarda en la SD (lo usa subir_sd.ps1).
 * Protocolo: el ESP32 responde "RXOK"; la PC manda bloques de 4096 B y espera una 'K' despues de cada uno. */
static void rx_archivo(const char *l)
{
    char nom[40]; unsigned tam = 0;
    if (sscanf(l, "RX %39s %u", nom, &tam) != 2 || tam == 0) { txt("RX: uso RX nombre bytes\r\n"); return; }
    silencio_txt = 1;
    char path[64]; snprintf(path, sizeof path, "/sdcard/%s", nom);
    uint8_t *b = malloc(4096); FILE *f = NULL;
    if (!b || !sd_montar() || !(f = fopen(path, "wb"))) { txt("RXERR no se pudo abrir %s\r\n", path); goto out; }
    uart_flush_input(UART_NUM_0);
    txt("RXOK\r\n");
    unsigned got = 0;
    while (got < tam) {
        unsigned n = tam - got; if (n > 4096) n = 4096;
        unsigned k = 0;
        while (k < n) {
            int r = uart_read_bytes(UART_NUM_0, b + k, n - k, pdMS_TO_TICKS(3000));
            if (r <= 0) { txt("RXERR tiempo agotado en %u de %u\r\n", got + k, tam); goto out; }
            k += (unsigned)r;
        }
        if (fwrite(b, 1, n, f) != n) { txt("RXERR escritura SD en %u\r\n", got); goto out; }
        got += n;
        uart_write_bytes(UART_NUM_0, "K", 1);
    }
    fclose(f); f = NULL;
    txt("RXFIN %s: %u bytes guardados\r\n", nom, got);
out:
    if (f) fclose(f);
    free(b); silencio_txt = 0;
}

void player_tono(int fs, float seg, float amp) { tono_seg(fs, seg, amp); }

int player_cmd(const char *l)
{
    if (!strncmp(l, "RX ", 3)) { rx_archivo(l); return 1; }
    if (!strncmp(l, "MP3STOP", 7)) { mp3_stop = 1; return 1; }
    if (!strncmp(l, "MP3 ", 4)) {
        if (mp3_busy) { txt("MP3: ya hay una reproduccion en curso (MP3STOP)\r\n"); return 1; }
        strncpy(mp3_nombre, l + 4, sizeof mp3_nombre - 1); mp3_nombre[sizeof mp3_nombre - 1] = 0;
        mp3_busy = 1; xTaskCreatePinnedToCore(mp3_task, "mp3", 8192, NULL, 3, NULL, 1);
        return 1;
    }
    if (!strncmp(l, "TONEFS", 6)) {          /* TONEFS fs : 3 s de tono de 1 kHz a esa fs, para hallar desde que fs aparecen los cortes */
        int f = atoi(l + 6); if (f < 4000 || f > 48000) f = 16000;
        silencio_txt = 1; txt("TONEFS: 1 kHz a %d Hz (BCLK = %d Hz)\r\n", f, 32 * f); tono_seg(f, 3.0f, 0.4f); txt("TONEFS fin\r\n"); silencio_txt = 0; return 1;
    }
    if (!strncmp(l, "FSDEMO", 6)) {
        silencio_txt = 1; static const int F[5] = { 16000, 44100, 22050, 8000, 16000 };
        for (int i = 0; i < 5; i++) { txt("FSDEMO: tono de 1 kHz a %d Hz\r\n", F[i]); tono_seg(F[i], 1.0f, 0.4f); }
        txt("FSDEMO fin\r\n"); silencio_txt = 0; return 1;
    }
    if (!strncmp(l, "TONE1K MAX", 10)) {
        silencio_txt = 1; int prev = eq_activo; eq_activo = 0;
        txt("TONE1K: 1 kHz por el MAX98357A durante 4 s (EQ en bypass, amplitud 0.5)\r\n");
        tono_seg(16000, 4.0f, 0.5f);
        eq_activo = prev; txt("TONE1K fin\r\n"); silencio_txt = 0; return 1;
    }
    return 0;
}
