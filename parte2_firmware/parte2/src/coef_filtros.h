/* Generado por problema8.m (no editar a mano). fs = 16000 Hz, precision simple. */
#ifndef COEF_FILTROS_H
#define COEF_FILTROS_H

/* FIR paso-bajo, orden 64 (65 coeficientes), Hamming, fc = 4 kHz. Simetrico (fase lineal). */
#define FIR_N 65
static const float FIR_H[FIR_N] = {
    0.0f,    -0.000844841939f,    0.0f,    0.00109635422f,
    0.0f,    -0.00158471311f,    0.0f,    0.00234986353f,
    0.0f,    -0.00343734631f,    0.0f,    0.00490208576f,
    0.0f,    -0.00681490544f,    0.0f,    0.00927395746f,
    0.0f,    -0.0124255549f,    0.0f,    0.0165044162f,
    0.0f,    -0.0219178926f,    0.0f,    0.0294424053f,
    0.0f,    -0.0407562889f,    0.0f,    0.0602506697f,
    0.0f,    -0.104082115f,    0.0f,    0.3178505f,
    0.500386775f,    0.3178505f,    0.0f,    -0.104082115f,
    0.0f,    0.0602506697f,    0.0f,    -0.0407562889f,
    0.0f,    0.0294424053f,    0.0f,    -0.0219178926f,
    0.0f,    0.0165044162f,    0.0f,    -0.0124255549f,
    0.0f,    0.00927395746f,    0.0f,    -0.00681490544f,
    0.0f,    0.00490208576f,    0.0f,    -0.00343734631f,
    0.0f,    0.00234986353f,    0.0f,    -0.00158471311f,
    0.0f,    0.00109635422f,    0.0f,    -0.000844841939f,
    0.0f,
};

/* Biquad paso-bajo Butterworth de 2do orden, fc = 4 kHz: {b0, b1, b2, a1, a2}. */
/* Denominador 1 + a1 z^-1 + a2 z^-2 (convencion de MATLAB y de dsps_biquad_f32). */
static const float BQ_LP[5] = { 0.292893231f, 0.585786462f, 0.292893231f, 0.0f, 0.171572879f };

#endif
