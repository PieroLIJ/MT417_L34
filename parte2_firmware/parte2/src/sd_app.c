/* MT417 L3-4 - Problema 10(a): microSD por SPI (FAT32). Pines: SCK 18, MISO 19, MOSI 23, CS 5 (VSPI).
 * SDTEST mide la latencia de escritura de bloques de 512 bytes durante 60 s al ritmo de una grabacion
 * (fs = 16 kHz, 16 bits -> 32 kB/s = un bloque cada 15.6 ms) y despues la velocidad maxima de lectura/escritura. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <stdint.h>
#include <dirent.h>
#include <unistd.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_vfs_fat.h"
#include "sdmmc_cmd.h"
#include "driver/sdspi_host.h"
#include "driver/spi_common.h"
#include "esp_timer.h"
#include "driver/gpio.h"
#include "sd_app.h"
#include "bench_filtros.h"

#define MP "/sdcard"
static sdmmc_card_t *card;
static int montada = 0;

int sd_montar(void)
{
    if (montada) return 1;
    esp_vfs_fat_sdmmc_mount_config_t mc = {
        .format_if_mount_failed = false, .max_files = 4, .allocation_unit_size = 16 * 1024 };
    sdmmc_host_t host = SDSPI_HOST_DEFAULT();
    host.slot = SPI3_HOST;                     /* VSPI: 18/19/23 son sus pines nativos */
    host.max_freq_khz = 10000;                 /* 10 MHz: margen con cables sueltos */
    spi_bus_config_t bus = {
        .mosi_io_num = 23, .miso_io_num = 19, .sclk_io_num = 18,
        .data2_io_num = -1, .data3_io_num = -1, .max_transfer_sz = 4096 };
    gpio_set_pull_mode(19, GPIO_PULLUP_ONLY);       /* MISO */
    gpio_set_pull_mode(23, GPIO_PULLUP_ONLY);       /* MOSI */
    gpio_set_pull_mode(5,  GPIO_PULLUP_ONLY);       /* CS */
    esp_err_t r = spi_bus_initialize(host.slot, &bus, SDSPI_DEFAULT_DMA);
    if (r != ESP_OK) { txt("SD: error spi_bus_initialize (0x%x)\r\n", (unsigned)r); return 0; }
    sdspi_device_config_t slot = SDSPI_DEVICE_CONFIG_DEFAULT();
    slot.gpio_cs = 5; slot.host_id = host.slot;
    r = esp_vfs_fat_sdspi_mount(MP, &host, &slot, &mc, &card);
    if (r != ESP_OK) {
        txt("SD: no se pudo montar (0x%x). Revisa cableado, FAT32 y alimentacion 3V3.\r\n", (unsigned)r);
        spi_bus_free(host.slot);
        return 0;
    }
    montada = 1;
    return 1;
}

void sd_info(void)
{
    silencio_txt = 1;
    if (sd_montar()) {
        uint64_t tot = 0, lib = 0;
        esp_vfs_fat_info(MP, &tot, &lib);
        txt("SD OK: %s, %.2f GB de tarjeta, FAT: %.2f GB totales, %.2f GB libres\r\n", card->cid.name,
            (double)card->csd.capacity * card->csd.sector_size / 1e9, (double)tot / 1e9, (double)lib / 1e9);
    }
    silencio_txt = 0;
}

void sd_ls(void)
{
    if (!sd_montar()) return;
    DIR *d = opendir(MP);
    if (!d) { txt("SDLS: no se pudo abrir la raiz\r\n"); return; }
    struct dirent *e; int n = 0;
    while ((e = readdir(d)) != NULL) { txt("  %s\r\n", e->d_name); n++; }
    closedir(d);
    txt("SDLS: %d entradas\r\n", n);
}

static int cmp_u32(const void *a, const void *b)
{
    uint32_t x = *(const uint32_t *)a, y = *(const uint32_t *)b;
    return (x > y) - (x < y);
}

#define NBLK 3840            /* 60 s * 64 bloques/s */
static uint32_t lat[NBLK];
static uint8_t blk[512];
static uint8_t big[4096];

void sd_prueba(void)
{
    if (!sd_montar()) return;
    silencio_txt = 1;
    vTaskDelay(pdMS_TO_TICKS(600));
    memset(blk, 0xA5, sizeof blk);
    FILE *f = fopen(MP "/LAT.BIN", "wb");
    if (!f) { txt("SDTEST: no se pudo crear LAT.BIN\r\n"); silencio_txt = 0; return; }
    txt("SDTEST: escribiendo 3840 bloques de 512 B durante 60 s (un bloque cada 15.6 ms)...\r\n");
    int64_t t0 = esp_timer_get_time();
    for (int i = 0; i < NBLK; i++) {
        int64_t a = esp_timer_get_time();
        fwrite(blk, 1, sizeof blk, f);
        lat[i] = (uint32_t)(esp_timer_get_time() - a);
        int64_t sig = t0 + (int64_t)(i + 1) * 15625;
        int64_t resto = sig - esp_timer_get_time();
        if (resto > 2000) vTaskDelay(pdMS_TO_TICKS(resto / 1000));
        while (esp_timer_get_time() < sig) { }
    }
    int64_t tf = esp_timer_get_time();
    fclose(f);

    double suma = 0; uint32_t mx = 0; int c10 = 0, c50 = 0, c100 = 0;
    for (int i = 0; i < NBLK; i++) {
        suma += lat[i]; if (lat[i] > mx) mx = lat[i];
        if (lat[i] > 10000) c10++;
        if (lat[i] > 50000) c50++;
        if (lat[i] > 100000) c100++;
    }
    qsort(lat, NBLK, sizeof(uint32_t), cmp_u32);
    txt("SDTEST latencia de fwrite(512 B): media %.2f ms, p50 %.2f, p99 %.2f, p99.9 %.2f, MAXIMA %.2f ms\r\n",
        suma / NBLK / 1000.0, lat[NBLK / 2] / 1000.0, lat[(int)(NBLK * 0.99)] / 1000.0,
        lat[(int)(NBLK * 0.999)] / 1000.0, mx / 1000.0);
    txt("SDTEST bloques de mas de 10 ms: %d, de mas de 50 ms: %d, de mas de 100 ms: %d (duracion %.1f s)\r\n",
        c10, c50, c100, (tf - t0) / 1e6);
    txt("SDTEST memoria circular minima = maxima * 32 kB/s = %.0f bytes (usar el peor caso)\r\n", mx / 1e6 * 32000.0);

    /* velocidad maxima: escribir y leer 1 MB en bloques de 4 kB */
    memset(big, 0x5A, sizeof big);
    f = fopen(MP "/VEL.BIN", "wb");
    if (f) {
        int64_t a = esp_timer_get_time();
        for (int i = 0; i < 256; i++) fwrite(big, 1, sizeof big, f);
        fclose(f);
        double ts = (esp_timer_get_time() - a) / 1e6;
        f = fopen(MP "/VEL.BIN", "rb");
        a = esp_timer_get_time();
        while (fread(big, 1, sizeof big, f) == sizeof big) { }
        fclose(f);
        double tl = (esp_timer_get_time() - a) / 1e6;
        txt("SDTEST velocidad: escritura %.0f kB/s, lectura %.0f kB/s (1 MB en bloques de 4 kB)\r\n", 1024.0 / ts, 1024.0 / tl);
        unlink(MP "/VEL.BIN");
    }
    unlink(MP "/LAT.BIN");
    txt("SDTEST fin\r\n");
    silencio_txt = 0;
}
