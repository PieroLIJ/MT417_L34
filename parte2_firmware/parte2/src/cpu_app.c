/* MT417 L3-4 - Problema 12(c) y 11(c): carga de CPU por nucleo y por tarea con las estadisticas de FreeRTOS.
 * carga del nucleo = 100 % - % de su tarea IDLE; % por tarea = tiempo de ejecucion / tiempo transcurrido. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_heap_caps.h"
#include "cpu_app.h"
#include "bench_filtros.h"

#define MAXT 32
static TaskStatus_t A[MAXT], B[MAXT];
static int na = 0;
static uint32_t ta = 0;

void cpu_snapshot(void) { na = (int)uxTaskGetSystemState(A, MAXT, &ta); }

void cpu_reporte(const char *tag)
{
    uint32_t tb = 0; int nb = (int)uxTaskGetSystemState(B, MAXT, &tb);
    uint32_t dt = tb - ta;
    if (dt == 0 || nb == 0) { txt("CPU: sin datos (revisa las estadisticas de FreeRTOS en sdkconfig)\r\n"); return; }
    float idle0 = 0, idle1 = 0; char lin[220]; int k = 0; lin[0] = 0;
    for (int j = 0; j < nb; j++) {
        uint32_t d = B[j].ulRunTimeCounter;
        for (int i = 0; i < na; i++) if (A[i].xHandle == B[j].xHandle) { d -= A[i].ulRunTimeCounter; break; }
        float pct = 100.0f * (float)d / (float)dt;
        if (!strcmp(B[j].pcTaskName, "IDLE0")) idle0 = pct;
        else if (!strcmp(B[j].pcTaskName, "IDLE1")) idle1 = pct;
        else if (pct >= 0.2f && k < (int)sizeof(lin) - 30) k += snprintf(lin + k, sizeof(lin) - (size_t)k, " %s %.1f %%,", B[j].pcTaskName, (double)pct);
    }
    txt("MEM heap libre %u B, minimo historico %u B, bloque mayor %u B\r\n", (unsigned)esp_get_free_heap_size(), (unsigned)esp_get_minimum_free_heap_size(), (unsigned)heap_caps_get_largest_free_block(MALLOC_CAP_8BIT));
    txt("CPU %s (%.1f s): carga nucleo 0 = %.1f %%, nucleo 1 = %.1f %% | tareas:%s\r\n", tag, dt / 1e6, (double)(100.0f - idle0), (double)(100.0f - idle1), lin);
}

int cpu_cmd(const char *l)
{
    if (strncmp(l, "CPU", 3)) return 0;
    int s = atoi(l + 3); if (s < 1 || s > 60) s = 5;
    cpu_snapshot(); vTaskDelay(pdMS_TO_TICKS(1000 * s)); cpu_reporte("medida");
    return 1;
}
