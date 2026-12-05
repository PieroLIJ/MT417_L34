/* MT417 L3-4 - Hito 1 y Problema 7 (adquisicion con el INMP441)
 *
 *  - I2S0 (RX): INMP441, fs = 16 kHz, palabra de 24 bits justificada a la izquierda en 32.
 *  - Filtro paso-alto de primer orden (bloqueador de DC) antes de medir el nivel (7b).
 *  - I2S1 (TX): tono de 440 Hz por el MAX98357A (1 s sonando, 2 s en silencio) - Hito 1.
 *  - Puerto serie a 921600 baudios, dos usos:
 *      * en reposo: una linea de texto cada 0.5 s con el nivel del microfono en dBFS;
 *      * al recibir "CAP n\n": envia n segundos de audio CRUDO (24 bits, 3 bytes/muestra)
 *        a la PC (la RAM no alcanza para guardarlos). Lo recibe MATLAB (p7_capturar.m).
 *  - Comandos de texto: "CAP n" (n = 1..60 s), "TONO 0" / "TONO 1",
 *    "BENCH" (ciclos por muestra de los filtros, Problema 8e) y "SWP" (barrido filtrado para MATLAB).
 *
 * Conexiones (GPIO):
 *   INMP441    SCK->32   WS->33   SD->35   L/R->GND   VDD->3V3   GND->GND
 *   MAX98357A  BCLK->27  LRC->26  DIN->13  VIN->5V     GND->GND   (SD y GAIN sin conectar)
 *
 * Convencion de dBFS: 0 dBFS = senoidal de amplitud pico igual a la escala completa.
 */
#include <stdio.h>
#include <stdarg.h>
#include <stdint.h>
#include <string.h>
#include <math.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "driver/i2s_std.h"
#include "driver/gpio.h"
#include "driver/uart.h"
#include "bench_filtros.h"
#include "eq_app.h"
#include "rec_app.h"
#include "dwt.h"
#include "ui_app.h"
#include "lat.h"
#include "thd_app.h"
#include "esp_timer.h"

#define FS_HZ        16000
#define BLOQUE       256          /* muestras por bloque (16 ms) */
#define FC_HPF_HZ    20.0f        /* frecuencia de corte del paso-alto de DC */

#define PC_UART      UART_NUM_0
#define PC_BAUD      921600

#define MIC_BCLK     GPIO_NUM_32
#define MIC_WS       GPIO_NUM_33
#define MIC_DIN      GPIO_NUM_35
#define AMP_BCLK     GPIO_NUM_27
#define AMP_LRC      GPIO_NUM_26
#define AMP_DOUT     GPIO_NUM_13

#define TONO_HZ      440.0f
#define TONO_AMP     0.30f        /* fraccion de la escala completa */

static i2s_chan_handle_t rx_chan;
static i2s_chan_handle_t tx_chan;

static volatile int cap_seg    = 0;   /* >0: captura solicitada (segundos) */
static volatile int cap_activa = 0;   /* 1 mientras se transmite una captura */
static volatile int tono_on    = 1;
volatile int nivel_off         = 1;   /* 1 = ocultar las lineas MIC (comando NIVEL 0/1) */
volatile int silencio_txt      = 0;   /* 1 = no imprimir lineas de nivel (benchmark y barrido) */

/* ---------- puerto serie ---------- */
static void uart_iniciar(void)
{
    uart_config_t c = {
        .baud_rate  = PC_BAUD,
        .data_bits  = UART_DATA_8_BITS,
        .parity     = UART_PARITY_DISABLE,
        .stop_bits  = UART_STOP_BITS_1,
        .flow_ctrl  = UART_HW_FLOWCTRL_DISABLE,
        .source_clk = UART_SCLK_DEFAULT,
    };
    ESP_ERROR_CHECK(uart_driver_install(PC_UART, 1024, 16384, 0, NULL, 0));
    ESP_ERROR_CHECK(uart_param_config(PC_UART, &c));
}

void txt(const char *fmt, ...)
{
    char b[200];
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(b, sizeof b, fmt, ap);
    va_end(ap);
    if (n > 0) uart_write_bytes(PC_UART, b, (size_t)(n < (int)sizeof b ? n : (int)sizeof b - 1));
}

/* ---------- I2S ---------- */
#define TX_DESC   3        /* DMA de salida: descriptores x muestras (ESP-IDF por defecto: 6 x 240 = 90 ms; ahora 3 x 128 = 24 ms) */
#define TX_FRAMES 128
int tx_dma_frames = TX_DESC * TX_FRAMES;
volatile uint32_t tx_fs_req = 0, out_underrun = 0;
static volatile int tx_big_req = 0;
static uint32_t tx_fs_act = FS_HZ;
static int tx_big_act = 0;
#define TX_BIG_DESC   6    /* durante la reproduccion MP3: 6 x 256 = 1536 muestras (34.8 ms a 44.1 kHz) de colchon contra cortes */
#define TX_BIG_FRAMES 256
void tx_set_fs(uint32_t fs, int big)   /* cambia fs (y el tamano del DMA) del I2S1; la ejecuta la tarea de salida entre dos escrituras */
{
    if (fs == tx_fs_act && big == tx_big_act && !tx_fs_req) return;
    tx_big_req = big; tx_fs_req = fs;
    for (int i = 0; i < 300 && tx_fs_req; i++) vTaskDelay(1);
}
/* Con el reloj PLL por defecto, 16 y 8 kHz dan un divisor fraccionario exacto (39.0625, 78.125) y salen limpios; 44.1 y 22.05 kHz no
 * (14.17, 28.34): el BCLK tiene jitter y el MAX98357A suena a chispas. El APLL genera esas frecuencias con precision. */
static int usa_apll(uint32_t fs) { return !(fs == 16000 || fs == 8000); }
static void clk_tx(i2s_std_clk_config_t *c, uint32_t fs)
{
    i2s_std_clk_config_t t = I2S_STD_CLK_DEFAULT_CONFIG(fs);
    if (usa_apll(fs)) t.clk_src = I2S_CLK_SRC_APLL;
    *c = t;
}
static void tx_crear(uint32_t fs, int big)
{
    i2s_chan_config_t cfg_tx = I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_1, I2S_ROLE_MASTER);
    cfg_tx.dma_desc_num  = big ? TX_BIG_DESC : TX_DESC;
    cfg_tx.dma_frame_num = big ? TX_BIG_FRAMES : TX_FRAMES;
    ESP_ERROR_CHECK(i2s_new_channel(&cfg_tx, &tx_chan, NULL));
    i2s_std_config_t std_tx = {
        .slot_cfg = I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_16BIT, I2S_SLOT_MODE_STEREO),
        .gpio_cfg = {
            .mclk = I2S_GPIO_UNUSED, .bclk = AMP_BCLK, .ws = AMP_LRC,
            .dout = AMP_DOUT, .din = I2S_GPIO_UNUSED,
            .invert_flags = { 0, 0, 0 },
        },
    };
    clk_tx(&std_tx.clk_cfg, fs);
    ESP_ERROR_CHECK(i2s_channel_init_std_mode(tx_chan, &std_tx));
    ESP_ERROR_CHECK(i2s_channel_enable(tx_chan));
    tx_fs_act = fs; tx_big_act = big;
    tx_dma_frames = big ? TX_BIG_DESC * TX_BIG_FRAMES : TX_DESC * TX_FRAMES;
}
static void i2s_iniciar(void)
{
    /* RX: INMP441, 32 bits por slot, mono (canal izquierdo) */
    i2s_chan_config_t cfg_rx = I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_0, I2S_ROLE_MASTER);
    cfg_rx.dma_desc_num  = 16;      /* mas colchon DMA para no perder muestras al transmitir */
    cfg_rx.dma_frame_num = 256;
    ESP_ERROR_CHECK(i2s_new_channel(&cfg_rx, NULL, &rx_chan));
    i2s_std_config_t std_rx = {
        .clk_cfg  = I2S_STD_CLK_DEFAULT_CONFIG(FS_HZ),
        .slot_cfg = I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_32BIT, I2S_SLOT_MODE_MONO),
        .gpio_cfg = {
            .mclk = I2S_GPIO_UNUSED, .bclk = MIC_BCLK, .ws = MIC_WS,
            .dout = I2S_GPIO_UNUSED, .din = MIC_DIN,
            .invert_flags = { 0, 0, 0 },
        },
    };
    std_rx.slot_cfg.slot_mask = I2S_STD_SLOT_LEFT;     /* L/R del INMP441 a GND */
    ESP_ERROR_CHECK(i2s_channel_init_std_mode(rx_chan, &std_rx));

    /* TX: MAX98357A, 16 bits, estereo (L = R) */
    tx_crear(FS_HZ, 0);

    ESP_ERROR_CHECK(i2s_channel_enable(rx_chan));
}

/* ---------- tarea de captura (nucleo 1) ---------- */
/* Pausa del microfono (I2S0) mientras se reproduce: sus reloj BCLK (1.024 MHz) interfiere con el del amplificador salvo cuando fs es multiplo exacto. */
static volatile int rx_pausa = 0, rx_marcha = 1;
void rx_pausar(int p)
{
    rx_pausa = p;
    for (int i = 0; i < 100 && rx_marcha == p; i++) vTaskDelay(1);
}
static void tarea_mic(void *arg)
{
    static int32_t buf[BLOQUE];
    static uint8_t out[BLOQUE * 3];
    static float hp[BLOQUE];
    int bloques = 0;
    double acum = 0.0;
    float pico = 0.0f;
    long restante = 0;

    /* Paso-alto de 1er orden (bloqueador de DC): y[n] = x[n] - x[n-1] + R*y[n-1],
       con R = 1 - 2*pi*fc/fs  ->  corte de -3 dB cerca de fc. */
    const float R = 1.0f - 2.0f * (float)M_PI * FC_HPF_HZ / FS_HZ;
    float x1 = 0.0f, y1 = 0.0f;

    while (1) {
        size_t n = 0;
        if (rx_pausa) {
            if (rx_marcha) { i2s_channel_disable(rx_chan); rx_marcha = 0; }
            vTaskDelay(1); continue;
        }
        if (!rx_marcha) { i2s_channel_enable(rx_chan); rx_marcha = 1; }
        ESP_ERROR_CHECK(i2s_channel_read(rx_chan, buf, sizeof(buf), &n, portMAX_DELAY));
        int64_t t_ret = esp_timer_get_time();
        int m = (int)(n / sizeof(int32_t));

        if (!cap_activa && cap_seg > 0) {              /* iniciar captura: enviar cabecera */
            restante = (long)cap_seg * FS_HZ;
            cap_seg = 0;
            cap_activa = 1;
            uint8_t cab[14];
            uint32_t fs = FS_HZ, N = (uint32_t)restante;
            memcpy(cab, "MT417", 5);
            memcpy(cab + 5, &fs, 4);
            memcpy(cab + 9, &N, 4);
            cab[13] = 24;                              /* bits por muestra */
            uart_write_bytes(PC_UART, cab, sizeof cab);
        }

        if (cap_activa) {                              /* enviar muestras crudas de 24 bits */
            int k = (m < restante) ? m : (int)restante;
            for (int i = 0; i < k; i++) {
                int32_t v = buf[i] >> 8;               /* 24 bits con signo */
                out[3 * i]     = (uint8_t)(v & 0xFF);
                out[3 * i + 1] = (uint8_t)((v >> 8) & 0xFF);
                out[3 * i + 2] = (uint8_t)((v >> 16) & 0xFF);
            }
            uart_write_bytes(PC_UART, out, (size_t)(3 * k));
            restante -= k;
            if (restante <= 0) { cap_activa = 0; bloques = 0; acum = 0.0; pico = 0.0f; }
            continue;
        }

        /* En reposo: nivel RMS y pico (ya sin DC), una linea cada ~0.5 s */
        for (int i = 0; i < m; i++) {
            float x = (float)((double)buf[i] / 2147483648.0);
            float y = x - x1 + R * y1;
            x1 = x; y1 = y;
            if (i < BLOQUE) hp[i] = y;
            acum += (double)y * y;
            if (fabsf(y) > pico) pico = fabsf(y);
        }
        lat_mic(hp, m, t_ret);
        rec_bloque(hp, m);
        dwt_bloque(hp, m);
        thd_bloque(hp, m);
        if (modo_mon) eq_mon_bloque(hp, m);
        bloques++;

        if (bloques >= 31) {
            float rms = (float)sqrt(acum / (bloques * BLOQUE));
            float db = 20.0f * log10f(rms * 1.41421356f + 1e-9f);   /* dBFS de senoidal equivalente */
            int barras = (int)((db + 90.0f) / 3.0f);
            if (barras < 0) barras = 0;
            if (barras > 30) barras = 30;
            char barra[32];
            for (int i = 0; i < 30; i++) barra[i] = (i < barras) ? '#' : '.';
            barra[30] = 0;
            if (!silencio_txt && !nivel_off) txt("MIC  %6.1f dBFS  pico %5.3f  |%s|\r\n", db, pico, barra);
            bloques = 0; acum = 0.0; pico = 0.0f;
        }
    }
}

/* ---------- tarea del tono (nucleo 0) ---------- */
static void tarea_tono(void *arg)
{
    static int16_t buf[BLOQUE * 2];
    float fase = 0.0f;
    const float dfase = 2.0f * (float)M_PI * TONO_HZ / FS_HZ;
    float ganancia = 0.0f;
    long muestra = 0;

    while (1) {
        if (tx_fs_req) {                                /* cambio de frecuencia sin clics: silencio, parar, reconfigurar, arrancar */
            static int16_t cero[BLOQUE * 2]; size_t ez = 0;
            memset(cero, 0, sizeof cero);
            i2s_channel_write(tx_chan, cero, sizeof(cero), &ez, portMAX_DELAY);
            i2s_channel_write(tx_chan, cero, sizeof(cero), &ez, portMAX_DELAY);
            i2s_channel_disable(tx_chan);
            if (tx_big_req == tx_big_act && usa_apll(tx_fs_req) == usa_apll(tx_fs_act)) {              /* mismo DMA: solo cambiar el reloj (menos clic) */
                i2s_std_clk_config_t clk; clk_tx(&clk, tx_fs_req);
                i2s_channel_reconfig_std_clock(tx_chan, &clk);
                i2s_channel_enable(tx_chan);
                tx_fs_act = tx_fs_req;
            } else {                                     /* otro tamano de DMA: recrear el canal */
                i2s_del_channel(tx_chan);
                tx_crear(tx_fs_req, tx_big_req);
            }
            tx_fs_req = 0;
        }
        if (modo_mon) {                                 /* Monitorear: salida = bloques del EQ */
            static int16_t mb[BLOQUE];
            if (xQueueReceive(q_mon, mb, pdMS_TO_TICKS(50))) {
                for (int i = 0; i < BLOQUE; i++) { buf[2 * i] = mb[i]; buf[2 * i + 1] = mb[i]; }
            } else {
                memset(buf, 0, sizeof buf);
                if (play_activo) out_underrun++;        /* la cola se vacio: subdesbordamiento */
            }
            size_t ew = 0;
            ESP_ERROR_CHECK(i2s_channel_write(tx_chan, buf, sizeof(buf), &ew, portMAX_DELAY));
            continue;
        }
        for (int i = 0; i < BLOQUE; i++) {
            long t = muestra % (3L * FS_HZ);
            int sonar = tono_on && !cap_activa && cap_seg == 0 && (t < FS_HZ);
            float objetivo = sonar ? TONO_AMP : 0.0f;
            ganancia += (objetivo - ganancia) * 0.002f;
            int16_t s = (int16_t)(32767.0f * ganancia * sinf(fase));
            buf[2 * i] = s;
            buf[2 * i + 1] = s;
            fase += dfase;
            if (fase > 2.0f * (float)M_PI) fase -= 2.0f * (float)M_PI;
            muestra++;
        }
        size_t escritos = 0;
        ESP_ERROR_CHECK(i2s_channel_write(tx_chan, buf, sizeof(buf), &escritos, portMAX_DELAY));
    }
}

/* ---------- comandos desde la PC (nucleo 0) ---------- */
static void procesar(const char *l)
{
    int s;
    if (sscanf(l, "CAP %d", &s) == 1 && s >= 1 && s <= 60) cap_seg = s;
    else if (strncmp(l, "NIVEL 0", 7) == 0) nivel_off = 1;
    else if (strncmp(l, "NIVEL 1", 7) == 0) nivel_off = 0;
    else if (strncmp(l, "TONO 0", 6) == 0) tono_on = 0;
    else if (strncmp(l, "TONO 1", 6) == 0) tono_on = 1;
    else if (strncmp(l, "BENCH", 5) == 0) bench_ejecutar();
    else if (strncmp(l, "SWP", 3) == 0) bench_barrido();
    else if (eq_cmd(l)) { }
}

static void tarea_cmd(void *arg)
{
    char linea[48];
    int n = 0;
    while (1) {
        uint8_t c;
        if (uart_read_bytes(PC_UART, &c, 1, pdMS_TO_TICKS(100)) <= 0) continue;
        if (c == '\n' || c == '\r') {
            linea[n] = 0;
            if (n > 0) procesar(linea);
            n = 0;
        } else if (n < (int)sizeof(linea) - 1) {
            linea[n++] = (char)c;
        }
    }
}

void app_main(void)
{
    uart_iniciar();
    i2s_iniciar();
    eq_app_iniciar();
    ui_iniciar();
    txt("\r\n=== MT417 L3-4: Hito 1 + Problema 7, fs = %d Hz, UART %d baud ===\r\n", FS_HZ, PC_BAUD);
    xTaskCreatePinnedToCore(tarea_tono, "tono", 4096, NULL, 5, NULL, 0);
    xTaskCreatePinnedToCore(tarea_cmd,  "cmd",  8192, NULL, 4, NULL, 0);
    xTaskCreatePinnedToCore(tarea_mic,  "mic",  4096, NULL, 5, NULL, 1);
}
