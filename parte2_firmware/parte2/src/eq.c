/* MT417 L3-4 - Problema 9: ecualizador de 3 bandas (low-shelf + peaking + high-shelf).
 * Coeficientes: Audio EQ Cookbook (Bristow-Johnson), A = 10^(dB/40), w0 = 2 pi f0/fs, alpha = sin(w0)/(2Q).
 * Convencion esp-dsp: coef = [b0 b1 b2 a1 a2] con denominador 1 + a1 z^-1 + a2 z^-2 (a0 normalizado a 1). */
#include <math.h>
#include <string.h>
#include "dsps_biquad.h"
#include "eq.h"

#define Q_EQ 0.707f

static void calc(float *c, int tipo, float fs, float f0, float Q, float dB)
{
    float A  = powf(10.0f, dB / 40.0f);
    float w0 = 2.0f * (float)M_PI * f0 / fs;
    float cs = cosf(w0), sn = sinf(w0);
    float al = sn / (2.0f * Q);
    float sA = 2.0f * sqrtf(A) * al;
    float b0, b1, b2, a0, a1, a2;
    if (tipo == 1) {                         /* peaking */
        b0 = 1 + al * A;  b1 = -2 * cs;  b2 = 1 - al * A;
        a0 = 1 + al / A;  a1 = -2 * cs;  a2 = 1 - al / A;
    } else if (tipo == 0) {                  /* low-shelf */
        b0 =      A * ((A + 1) - (A - 1) * cs + sA);
        b1 =  2 * A * ((A - 1) - (A + 1) * cs);
        b2 =      A * ((A + 1) - (A - 1) * cs - sA);
        a0 =          (A + 1) + (A - 1) * cs + sA;
        a1 = -2 *     ((A - 1) + (A + 1) * cs);
        a2 =          (A + 1) + (A - 1) * cs - sA;
    } else {                                 /* high-shelf */
        b0 =      A * ((A + 1) + (A - 1) * cs + sA);
        b1 = -2 * A * ((A - 1) + (A + 1) * cs);
        b2 =      A * ((A + 1) + (A - 1) * cs - sA);
        a0 =          (A + 1) - (A - 1) * cs + sA;
        a1 =  2 *     ((A - 1) - (A + 1) * cs);
        a2 =          (A + 1) - (A - 1) * cs - sA;
    }
    c[0] = b0 / a0; c[1] = b1 / a0; c[2] = b2 / a0; c[3] = a1 / a0; c[4] = a2 / a0;
}

static float sec_db(const float *c, float w)
{
    float c1 = cosf(w), s1 = -sinf(w), c2 = cosf(2 * w), s2 = -sinf(2 * w);
    float nr = c[0] + c[1] * c1 + c[2] * c2, ni = c[1] * s1 + c[2] * s2;
    float dr = 1 + c[3] * c1 + c[4] * c2,    di = c[3] * s1 + c[4] * s2;
    return 10.0f * log10f((nr * nr + ni * ni) / (dr * dr + di * di + 1e-30f));
}

float eq_f_agudos(float fs) { return (fs >= 32000.0f) ? 8000.0f : fs / 4.0f; }

void eq_init(eq_t *e, float fs)
{
    memset(e, 0, sizeof *e);
    e->fs = fs;
    portMUX_INITIALIZE(&e->mux);
    float g0[3] = { 0, 0, 0 };
    eq_set(e, g0);
    e->bank[e->active] = e->bank[e->active ^ 1];
    e->pend = 0;
    e->pre_cur = 1.0f;
}

void eq_set(eq_t *e, const float gdb[3])
{
    eq_bank_t t;
    calc(t.coef[0], 0, e->fs, 200.0f,   Q_EQ, gdb[0]);
    calc(t.coef[1], 1, e->fs, 1000.0f,  Q_EQ, gdb[1]);
    calc(t.coef[2], 2, e->fs, eq_f_agudos(e->fs), Q_EQ, gdb[2]);

    /* Margen (Problema 9c): preatenuacion = maximo de la respuesta total, solo si es > 0 dB */
    float pk = -1e9f;
    for (int k = 0; k < 200; k++) {
        float f = 20.0f * powf(0.49f * e->fs / 20.0f, (float)k / 199.0f);
        float w = 2.0f * (float)M_PI * f / e->fs;
        float d = sec_db(t.coef[0], w) + sec_db(t.coef[1], w) + sec_db(t.coef[2], w);
        if (d > pk) pk = d;
    }
    t.pre = (pk > 0.0f) ? powf(10.0f, -pk / 20.0f) : 1.0f;

    portENTER_CRITICAL(&e->mux);
    e->bank[e->active ^ 1] = t;
    memcpy(e->gdb, gdb, sizeof e->gdb);
    e->pend = 1;
    portEXIT_CRITICAL(&e->mux);
}

void eq_process(eq_t *e, const float *x, float *y, int n)
{
    portENTER_CRITICAL(&e->mux);
    if (e->pend) { e->active ^= 1; e->pend = 0; }    /* conmutacion al inicio del bloque */
    eq_bank_t *b = &e->bank[e->active];
    portEXIT_CRITICAL(&e->mux);

    float g0 = e->pre_cur, step = (b->pre - g0) / (float)n;
    for (int i = 0; i < n; i++) e->tmp[i] = x[i] * (g0 + step * (float)(i + 1));   /* rampa de la preatenuacion */
    e->pre_cur = b->pre;

    dsps_biquad_f32_ae32(e->tmp, y,      n, b->coef[0], e->w[0]);
    dsps_biquad_f32_ae32(y,      e->tmp, n, b->coef[1], e->w[1]);
    dsps_biquad_f32_ae32(e->tmp, y,      n, b->coef[2], e->w[2]);

    for (int i = 0; i < n; i++) {                    /* limitador duro de seguridad */
        if (y[i] >  0.98f) { y[i] =  0.98f; e->clips++; }
        if (y[i] < -0.98f) { y[i] = -0.98f; e->clips++; }
    }
}
