/* MT417 L3-4 - Problema 13(b),(c): DWT ortonormal (Haar y db2) por lifting y por convolucion, J = 5, tramas de 1024.
 * DWT      : reconstruccion perfecta y ciclos por trama (lifting vs convolucion)
 * WAVE 0/1 : energia por nivel (a5,d5..d1) del microfono, una linea cada ~0.5 s  */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <math.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_cpu.h"
#include "sdkconfig.h"
#include "dwt.h"
#include "bench_filtros.h"

#define N 1024
#define J 5
#define R3 1.7320508075688772f
#define S2 1.4142135623730951f

static float buf[N], tmp[N], orig[N], wb[N];
static volatile int wave_on = 0;

/* ---- lifting (extension periodica en cada nivel) ---- */
static void paso_lift(float *x, int n, int db2)
{
    int m = n / 2; float *s = tmp, *d = tmp + m;
    if (!db2) {
        for (int i = 0; i < m; i++) { float dd = x[2 * i + 1] - x[2 * i]; s[i] = (x[2 * i] + 0.5f * dd) * S2; d[i] = dd / S2; }
    } else {
        for (int i = 0; i < m; i++) { s[i] = x[2 * i] + R3 * x[2 * i + 1]; d[i] = x[2 * i + 1]; }
        d[0] -= (R3 / 4) * s[0] + ((R3 - 2) / 4) * s[m - 1];
        for (int i = 1; i < m; i++) d[i] -= (R3 / 4) * s[i] + ((R3 - 2) / 4) * s[i - 1];
        for (int i = 0; i < m - 1; i++) s[i] -= d[i + 1];
        s[m - 1] -= d[0];
        const float ks = (R3 - 1) / S2, kd = (R3 + 1) / S2;
        for (int i = 0; i < m; i++) { s[i] *= ks; d[i] *= kd; }
    }
    memcpy(x, tmp, (size_t)n * sizeof(float));
}
static void ipaso_lift(float *x, int n, int db2)
{
    int m = n / 2; float *s = x, *d = x + m;
    if (!db2) {
        for (int i = 0; i < m; i++) { float ss = s[i] / S2, dd = d[i] * S2, e = ss - 0.5f * dd; tmp[2 * i] = e; tmp[2 * i + 1] = dd + e; }
    } else {
        const float ks = S2 / (R3 - 1), kd = S2 / (R3 + 1);
        for (int i = 0; i < m; i++) { s[i] *= ks; d[i] *= kd; }
        for (int i = 0; i < m - 1; i++) s[i] += d[i + 1];
        s[m - 1] += d[0];
        d[0] += (R3 / 4) * s[0] + ((R3 - 2) / 4) * s[m - 1];
        for (int i = 1; i < m; i++) d[i] += (R3 / 4) * s[i] + ((R3 - 2) / 4) * s[i - 1];
        for (int i = 0; i < m; i++) { tmp[2 * i] = s[i] - R3 * d[i]; tmp[2 * i + 1] = d[i]; }
    }
    memcpy(x, tmp, (size_t)n * sizeof(float));
}
static void dwt_lift(float *x, int db2)  { for (int j = 0, n = N; j < J; j++, n >>= 1) paso_lift(x, n, db2); }
static void idwt_lift(float *x, int db2) { for (int j = J - 1; j >= 0; j--) ipaso_lift(x, N >> j, db2); }

/* ---- convolucion circular con el banco de dos canales h, g ---- */
static const float H_HAAR[2] = { 0.70710678f, 0.70710678f };
static const float H_DB2[4]  = { 0.48296291f, 0.83651630f, 0.22414387f, -0.12940952f };
static void paso_conv(float *x, int n, const float *h, int L)
{
    int m = n / 2;
    for (int i = 0; i < m; i++) {
        float a = 0, dd = 0;
        for (int k = 0; k < L; k++) { float v = x[(2 * i + k) & (n - 1)]; a += h[k] * v; dd += ((k & 1) ? -1.0f : 1.0f) * h[L - 1 - k] * v; }
        tmp[i] = a; tmp[m + i] = dd;
    }
    memcpy(x, tmp, (size_t)n * sizeof(float));
}
static void ipaso_conv(float *x, int n, const float *h, int L)
{
    int m = n / 2; memset(tmp, 0, (size_t)n * sizeof(float));
    for (int i = 0; i < m; i++)
        for (int k = 0; k < L; k++) tmp[(2 * i + k) & (n - 1)] += h[k] * x[i] + ((k & 1) ? -1.0f : 1.0f) * h[L - 1 - k] * x[m + i];
    memcpy(x, tmp, (size_t)n * sizeof(float));
}
static void dwt_conv(float *x, const float *h, int L)  { for (int j = 0, n = N; j < J; j++, n >>= 1) paso_conv(x, n, h, L); }
static void idwt_conv(float *x, const float *h, int L) { for (int j = J - 1; j >= 0; j--) ipaso_conv(x, N >> j, h, L); }

static void bench_uno(const char *nom, int db2, int conv)
{
    const float *h = db2 ? H_DB2 : H_HAAR; int L = db2 ? 4 : 2;
    uint32_t mf = 0xFFFFFFFF, mi = 0xFFFFFFFF; float err = 0;
    for (int r = 0; r < 60; r++) {
        memcpy(buf, orig, sizeof(buf));
        uint32_t c0 = esp_cpu_get_cycle_count();
        if (conv) dwt_conv(buf, h, L); else dwt_lift(buf, db2);
        uint32_t c1 = esp_cpu_get_cycle_count();
        if (conv) idwt_conv(buf, h, L); else idwt_lift(buf, db2);
        uint32_t c2 = esp_cpu_get_cycle_count();
        if (c1 - c0 < mf) mf = c1 - c0;
        if (c2 - c1 < mi) mi = c2 - c1;
    }
    for (int i = 0; i < N; i++) { float e = fabsf(buf[i] - orig[i]); if (e > err) err = e; }
    double cpu_mhz = CONFIG_ESP_DEFAULT_CPU_FREQ_MHZ;
    txt("DWT %-5s %-11s directa %7u  inversa %7u ciclos/trama (%.0f us + %.0f us)  CPU a 16 kHz: %.2f %%  error PR %.2e\r\n",
        nom, conv ? "convolucion" : "lifting", (unsigned)mf, (unsigned)mi, mf / cpu_mhz, mi / cpu_mhz,
        100.0 * (mf + mi) / (cpu_mhz * 1e6 * (double)N / 16000.0), (double)err);
}

static void bench_dwt(void)
{
    int prev = wave_on; wave_on = 0; silencio_txt = 1;
    vTaskDelay(pdMS_TO_TICKS(300));
    uint32_t x = 2463534242u;
    for (int i = 0; i < N; i++) { x ^= x << 13; x ^= x >> 17; x ^= x << 5; orig[i] = ((float)(x & 0xFFFF) / 65535.0f - 0.5f); }
    txt("DWT: J = %d, tramas de %d muestras, reloj %d MHz (minimo de 60 repeticiones)\r\n", J, N, CONFIG_ESP_DEFAULT_CPU_FREQ_MHZ);
    bench_uno("haar", 0, 0); bench_uno("haar", 0, 1);
    bench_uno("db2", 1, 0);  bench_uno("db2", 1, 1);
    txt("DWT fin\r\n");
    silencio_txt = 0; wave_on = prev;
}

/* ---- energia por nivel en tiempo real (db2) ---- */
void dwt_bloque(const float *hp, int m)
{
    static int n = 0, nfr = 0; static double E[6];
    if (!wave_on) { n = 0; nfr = 0; return; }
    for (int i = 0; i < m; i++) { wb[n++] = hp[i]; if (n == N) {
        n = 0;
        memcpy(buf, wb, sizeof(buf));
        dwt_lift(buf, 1);
        static const int lo[6] = { 0, 32, 64, 128, 256, 512 }, hi[6] = { 32, 64, 128, 256, 512, 1024 };
        for (int b = 0; b < 6; b++) { double e = 0; for (int k = lo[b]; k < hi[b]; k++) e += (double)buf[k] * buf[k]; E[b] += e / N; }
        if (++nfr == 8) {
            txt("WAVE  a5(0-250) %6.1f | d5(250-500) %6.1f | d4(.5-1k) %6.1f | d3(1-2k) %6.1f | d2(2-4k) %6.1f | d1(4-8k) %6.1f dB\r\n",
                10 * log10(E[0] / 8 + 1e-12), 10 * log10(E[1] / 8 + 1e-12), 10 * log10(E[2] / 8 + 1e-12),
                10 * log10(E[3] / 8 + 1e-12), 10 * log10(E[4] / 8 + 1e-12), 10 * log10(E[5] / 8 + 1e-12));
            nfr = 0; memset(E, 0, sizeof(E));
        }
    } }
}

int dwt_cmd(const char *l)
{
    if (!strncmp(l, "DWT", 3)) { bench_dwt(); return 1; }
    if (!strncmp(l, "WAVE 1", 6)) { wave_on = 1; return 1; }
    if (!strncmp(l, "WAVE 0", 6)) { wave_on = 0; return 1; }
    return 0;
}
