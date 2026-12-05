FILE(GLOB_RECURSE app_sources ${CMAKE_SOURCE_DIR}/src/*.*)

idf_component_register(SRCS ${app_sources}
                       PRIV_REQUIRES esp_driver_i2s esp_driver_gpio esp_driver_uart espressif__esp-dsp esp_hw_support esp_adc esp_driver_dac fatfs sdmmc esp_driver_sdspi esp_driver_spi vfs esp_timer esp_driver_i2c chmorgan__esp-libhelix-mp3)
