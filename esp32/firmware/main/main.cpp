// Nükleer Savaşı: tek başına çalışan ESP32 yazılımı (Tactility gerekmez). Ekran, dokunma, kayıt ve Wi-Fi burada.
// Oyunun kendisi ../../main/Source/game.c ve hd.h içinde.
#include "game.h"
#include "net.h"

#include <atomic>
#include <initializer_list>
#include <math.h>
#include <string.h>

#include <driver/gpio.h>
#include <driver/spi_master.h>
#include <esp_event.h>
#include <esp_heap_caps.h>
#include <esp_lcd_panel_io.h>
#include <esp_log.h>
#include <esp_mac.h>
#include <esp_netif.h>
#include <esp_partition.h>
#include <esp_random.h>
#include <esp_rom_sys.h>
#include <esp_timer.h>
#include <esp_wifi.h>
#include <freertos/FreeRTOS.h>
#include <freertos/queue.h>
#include <freertos/semphr.h>
#include <freertos/task.h>
#include <nvs.h>
#include <nvs_flash.h>

static const char* const TAG = "nukleer";

// Kablolar (30 bacaklı ESP32 kartı)
static constexpr gpio_num_t LCD_SCK = GPIO_NUM_18, LCD_MOSI = GPIO_NUM_23, LCD_CS = GPIO_NUM_15, LCD_DC = GPIO_NUM_13, LCD_RST = GPIO_NUM_4;
static constexpr gpio_num_t TOUCH_CLK = GPIO_NUM_25, TOUCH_DIN = GPIO_NUM_26, TOUCH_DO = GPIO_NUM_27, TOUCH_CS = GPIO_NUM_21;

static constexpr int BAND = 16, BUFFERS = 4; // bir şerit: 320 x 16 x 2 = 10 KB
static_assert(SCR_H % BAND == 0);

// ---- Ekran (ILI9341) ---------------------------------------------------------------------------
static esp_lcd_panel_io_handle_t lcd;
static QueueHandle_t free_buffers, sending; // boş şeritler ve gönderilmekte olanlar (sırayla biter)
static SemaphoreHandle_t lcd_lock;

static bool IRAM_ATTR band_sent(esp_lcd_panel_io_handle_t, esp_lcd_panel_io_event_data_t*, void*) {
    BaseType_t wake = pdFALSE;
    uint16_t* buffer;
    if (xQueueReceiveFromISR(sending, &buffer, &wake) == pdTRUE) xQueueSendFromISR(free_buffers, &buffer, &wake);
    return wake == pdTRUE;
}

static void command(int cmd, std::initializer_list<uint8_t> data = {}) {
    ESP_ERROR_CHECK(esp_lcd_panel_io_tx_param(lcd, cmd, data.size() ? data.begin() : nullptr, data.size()));
}

static bool open_display() {
    free_buffers = xQueueCreate(BUFFERS, sizeof(uint16_t*));
    sending = xQueueCreate(BUFFERS, sizeof(uint16_t*));
    lcd_lock = xSemaphoreCreateMutex();
    int got = 0;
    for (int i = 0; i < BUFFERS; i++) {
        auto* buffer = static_cast<uint16_t*>(heap_caps_malloc(SCR_W * BAND * 2, MALLOC_CAP_DMA | MALLOC_CAP_INTERNAL));
        if (buffer) { xQueueSend(free_buffers, &buffer, 0); got++; }
    }
    if (got < 2) return false;

    spi_bus_config_t bus = {};
    bus.sclk_io_num = LCD_SCK;
    bus.mosi_io_num = LCD_MOSI;
    bus.miso_io_num = bus.quadwp_io_num = bus.quadhd_io_num = -1;
    bus.max_transfer_sz = SCR_W * BAND * 2 + 16;
    ESP_ERROR_CHECK(spi_bus_initialize(SPI3_HOST, &bus, SPI_DMA_CH_AUTO));
    esp_lcd_panel_io_spi_config_t io = {};
    io.cs_gpio_num = LCD_CS;
    io.dc_gpio_num = LCD_DC;
    io.pclk_hz = 40 * 1000 * 1000;
    io.trans_queue_depth = BUFFERS;
    io.on_color_trans_done = band_sent;
    io.lcd_cmd_bits = io.lcd_param_bits = 8;
    ESP_ERROR_CHECK(esp_lcd_new_panel_io_spi(static_cast<esp_lcd_spi_bus_handle_t>(SPI3_HOST), &io, &lcd));

    gpio_set_direction(LCD_RST, GPIO_MODE_OUTPUT);
    gpio_set_level(LCD_RST, 0);
    vTaskDelay(pdMS_TO_TICKS(20));
    gpio_set_level(LCD_RST, 1);
    vTaskDelay(pdMS_TO_TICKS(130));
    command(0x01); // yazılımla sıfırla
    vTaskDelay(pdMS_TO_TICKS(130));
    command(0x11); // uyan
    vTaskDelay(pdMS_TO_TICKS(120));
    command(0xCF, { 0x00, 0xAA, 0xE0 });
    command(0xED, { 0x67, 0x03, 0x12, 0x81 });
    command(0xE8, { 0x8A, 0x01, 0x78 });
    command(0xCB, { 0x39, 0x2C, 0x00, 0x34, 0x02 });
    command(0xF7, { 0x20 });
    command(0xEA, { 0x00, 0x00 });
    command(0xC0, { 0x23 });
    command(0xC1, { 0x11 });
    command(0xC5, { 0x43, 0x4C });
    command(0xC7, { 0xA0 });
    command(0xB1, { 0x00, 0x1B });
    command(0xF2, { 0x00 });
    command(0x26, { 0x01 });
    command(0xE0, { 0x1F, 0x36, 0x36, 0x3A, 0x0C, 0x05, 0x4F, 0x87, 0x3C, 0x08, 0x11, 0x35, 0x19, 0x13, 0x00 });
    command(0xE1, { 0x00, 0x09, 0x09, 0x05, 0x13, 0x0A, 0x30, 0x78, 0x43, 0x07, 0x0E, 0x0A, 0x26, 0x2C, 0x1F });
    command(0xB7, { 0x07 });
    command(0xB6, { 0x08, 0x82, 0x27 });
    command(0x3A, { 0x55 }); // 16 bit renk
    command(0x36, { 0xE8 }); // yatay (MV), X ve Y aynalı, BGR
    return true;
}

#ifdef NS_TEST
static bool dump; // QEMU denemesi: kare seri porttan yazılır
#endif

static void send_band(int y, uint16_t* buffer) {
    xSemaphoreTake(lcd_lock, portMAX_DELAY);
#ifdef NS_TEST
    if (dump) for (int r = 0; r < BAND; r++) {
        printf("KARE %d ", y + r);
        for (int x = 0; x < SCR_W; x++) printf("%04x", buffer[r * SCR_W + x]);
        printf("\n");
    }
#endif
    const int x2 = SCR_W - 1, y2 = y + BAND - 1;
    // Komutlar, önceki şeritlerin gönderimi bitene kadar bekler
    command(0x2A, { 0, 0, static_cast<uint8_t>(x2 >> 8), static_cast<uint8_t>(x2 & 255) });
    command(0x2B, { static_cast<uint8_t>(y >> 8), static_cast<uint8_t>(y & 255), static_cast<uint8_t>(y2 >> 8), static_cast<uint8_t>(y2 & 255) });
#ifdef NS_TEST // QEMU ekran hattının DMA kesmesini taklit etmez
    xQueueSend(free_buffers, &buffer, portMAX_DELAY);
#else
    xQueueSend(sending, &buffer, portMAX_DELAY);
    ESP_ERROR_CHECK(esp_lcd_panel_io_tx_color(lcd, 0x2C, buffer, SCR_W * BAND * 2));
#endif
    xSemaphoreGive(lcd_lock);
}

// ---- Çizim: iki çekirdek şeritleri paylaşır ----------------------------------------------------
static Game* game;
static int calibration_step = -1; // -1: oyun, 0-2: dokunma ayarı
static std::atomic<int> next_row;
static TaskHandle_t helper, main_task;

static void draw_bands() {
    int y;
    while ((y = next_row.fetch_add(BAND)) < SCR_H) {
        uint16_t* buffer;
        xQueueReceive(free_buffers, &buffer, portMAX_DELAY);
        if (calibration_step >= 0) game_render_calibration(game, buffer, y, y + BAND, calibration_step);
        else game_render(game, buffer, y, y + BAND);
        send_band(y, buffer);
    }
}

static void helper_task(void*) {
    while (true) {
        ulTaskNotifyTake(pdTRUE, portMAX_DELAY);
        draw_bands();
        xTaskNotifyGive(main_task);
    }
}

static void draw_frame() {
    next_row = 0;
    xTaskNotifyGive(helper);
    draw_bands();
    ulTaskNotifyTake(pdTRUE, portMAX_DELAY);
}

// ---- Dokunma (XPT2046) -------------------------------------------------------------------------
struct Calibration { float x[3], y[3]; }; // ekran = a*ham_x + b*ham_y + c; yön ve ayna farkını da çözer
static Calibration calibration;

static void open_touch() {
    for (gpio_num_t pin : { TOUCH_CLK, TOUCH_DIN, TOUCH_CS }) gpio_set_direction(pin, GPIO_MODE_OUTPUT);
    gpio_set_direction(TOUCH_DO, GPIO_MODE_INPUT);
    gpio_set_level(TOUCH_CS, 1);
    gpio_set_level(TOUCH_CLK, 0);
}

static int touch_command(uint8_t value) {
    int result = 0;
    for (int i = 7; i >= 0; i--) {
        gpio_set_level(TOUCH_DIN, value >> i & 1);
        esp_rom_delay_us(1);
        gpio_set_level(TOUCH_CLK, 1);
        esp_rom_delay_us(1);
        gpio_set_level(TOUCH_CLK, 0);
    }
    for (int i = 0; i < 16; i++) {
        gpio_set_level(TOUCH_CLK, 1);
        esp_rom_delay_us(1);
        gpio_set_level(TOUCH_CLK, 0);
        esp_rom_delay_us(1);
        result = result << 1 | gpio_get_level(TOUCH_DO);
    }
    return result >> 4 & 0xFFF; // ilk cevap biti saatin inişinde hazır olur
}

static bool read_raw(int* x, int* y) {
    int sx[5], sy[5], n = 0;
    gpio_set_level(TOUCH_CS, 0);
    for (int i = 0; i < 5; i++) {
        const int rx = touch_command(0xD0), ry = touch_command(0x90);
        if (rx <= 150 || rx >= 3950 || ry <= 150 || ry >= 3950) continue;
        int k = n++;
        for (; k > 0 && sx[k - 1] > rx; k--) sx[k] = sx[k - 1];
        sx[k] = rx;
        for (k = n - 1; k > 0 && sy[k - 1] > ry; k--) sy[k] = sy[k - 1];
        sy[k] = ry;
    }
    gpio_set_level(TOUCH_CS, 1);
    if (n < 4 || sx[n - 1] - sx[0] > 400 || sy[n - 1] - sy[0] > 400) return false;
    *x = sx[n / 2];
    *y = sy[n / 2];
    return true;
}

static bool read_touch(int* x, int* y) {
    int rx, ry;
    if (!read_raw(&rx, &ry)) return false;
    const int px = static_cast<int>(calibration.x[0] * rx + calibration.x[1] * ry + calibration.x[2]);
    const int py = static_cast<int>(calibration.y[0] * rx + calibration.y[1] * ry + calibration.y[2]);
    *x = px < 0 ? 0 : px >= SCR_W ? SCR_W - 1 : px;
    *y = py < 0 ? 0 : py >= SCR_H ? SCR_H - 1 : py;
    return true;
}

// ---- Kayıt -------------------------------------------------------------------------------------
static nvs_handle_t storage;
static void store(const char* key, const void* data, size_t size) {
    if (nvs_set_blob(storage, key, data, size) == ESP_OK) nvs_commit(storage);
}
static bool load(const char* key, void* data, size_t size) {
    size_t got = size;
    return nvs_get_blob(storage, key, data, &got) == ESP_OK && got == size;
}

static void calibrate() {
    while (true) {
        float rx[3], ry[3];
        for (int i = 0; i < 3; i++) {
            calibration_step = i;
            draw_frame();
            int x, y, up = 0;
            while (up < 8) { up = read_raw(&x, &y) ? 0 : up + 1; vTaskDelay(pdMS_TO_TICKS(15)); } // parmak kalksın
            int sum_x = 0, sum_y = 0, n = 0;
            while (n < 12) {
                if (read_raw(&x, &y)) { if (n >= 4) { sum_x += x; sum_y += y; } n++; } else sum_x = sum_y = n = 0;
                vTaskDelay(pdMS_TO_TICKS(15));
            }
            rx[i] = sum_x / 8.0f;
            ry[i] = sum_y / 8.0f;
        }
        const float ax = rx[1] - rx[0], ay = ry[1] - ry[0], bx = rx[2] - rx[0], by = ry[2] - ry[0], det = ax * by - ay * bx;
        if (fabsf(det) < 400000) continue; // hedeflere basılmadı, baştan
        for (int k = 0; k < 2; k++) {
            float* c = k ? calibration.y : calibration.x;
            const float p = CALIBRATION[1][k] - CALIBRATION[0][k], q = CALIBRATION[2][k] - CALIBRATION[0][k];
            c[0] = (p * by - q * ay) / det;
            c[1] = (q * ax - p * bx) / det;
            c[2] = CALIBRATION[0][k] - c[0] * rx[0] - c[1] * ry[0];
        }
        store("dokunma", &calibration, sizeof(calibration));
        calibration_step = -1;
        return;
    }
}

// ---- Wi-Fi: kutu kendi ağını açar, yalnız oda açıkken ------------------------------------------
static char wifi_name[16], wifi_password[12];
static bool wifi_on, wifi_ready;

static bool open_wifi() {
    if (!wifi_ready) {
        if (esp_netif_init() != ESP_OK || esp_event_loop_create_default() != ESP_OK || !esp_netif_create_default_wifi_ap()) return false;
        wifi_ready = true;
    }
    wifi_init_config_t init = WIFI_INIT_CONFIG_DEFAULT();
    if (esp_wifi_init(&init) != ESP_OK) { esp_wifi_deinit(); return false; }
    wifi_config_t config = {};
    strcpy(reinterpret_cast<char*>(config.ap.ssid), wifi_name);
    strcpy(reinterpret_cast<char*>(config.ap.password), wifi_password);
    config.ap.max_connection = 4;
    config.ap.channel = 6;
    config.ap.authmode = WIFI_AUTH_WPA2_PSK;
    if (esp_wifi_set_mode(WIFI_MODE_AP) != ESP_OK || esp_wifi_set_config(WIFI_IF_AP, &config) != ESP_OK || esp_wifi_start() != ESP_OK) { esp_wifi_deinit(); return false; }
    wifi_on = true;
    return true;
}
static void close_wifi() {
    if (!wifi_on) return;
    esp_wifi_stop();
    esp_wifi_deinit();
    wifi_on = false;
}

extern const uint8_t page_start[] asm("_binary_oyun_hd_html_gz_start"), page_end[] asm("_binary_oyun_hd_html_gz_end");

extern "C" void app_main() {
    esp_err_t e = nvs_flash_init();
    if (e != ESP_OK) { nvs_flash_erase(); e = nvs_flash_init(); }
    ESP_ERROR_CHECK(e);
    ESP_ERROR_CHECK(nvs_open("nukleer", NVS_READWRITE, &storage));

    const esp_partition_t* part = esp_partition_find_first(ESP_PARTITION_TYPE_DATA, static_cast<esp_partition_subtype_t>(0x40), "veri");
    const void* assets = nullptr;
    esp_partition_mmap_handle_t map;
    if (!part || esp_partition_mmap(part, 0, part->size, ESP_PARTITION_MMAP_DATA, &assets, &map) != ESP_OK || memcmp(assets, "NSV1", 4) != 0) {
        ESP_LOGE(TAG, "Resim dosyasi yok: .bin dosyasini 0x0 adresinden yeniden yukle");
        return;
    }
    game_set_assets(static_cast<const uint8_t*>(assets));

    if (!load("ag", wifi_password, sizeof(wifi_password))) {
        snprintf(wifi_password, sizeof(wifi_password), "%08u", static_cast<unsigned>(esp_random() % 100000000));
        store("ag", wifi_password, sizeof(wifi_password));
    }
    uint8_t mac[6] = {};
    esp_read_mac(mac, ESP_MAC_WIFI_SOFTAP);
    snprintf(wifi_name, sizeof(wifi_name), "NUKLEER-%02X", mac[5]);
    game_set_wifi(wifi_name, wifi_password);

    SaveData save = {};
    load("kayit", &save, sizeof(save));
    game = game_create(&save, esp_random(), true);
    main_task = xTaskGetCurrentTaskHandle();
    if (!game || !open_display() || xTaskCreatePinnedToCore(helper_task, "cizim", 4096, nullptr, 2, &helper, 0) != pdPASS) {
        ESP_LOGE(TAG, "Bellek yetmedi");
        return;
    }
    vTaskPrioritySet(nullptr, 2);
    open_touch();
    draw_frame();
    command(0x29); // ilk resim hazır, ekranı aç
#ifndef NS_TEST
    if (!load("dokunma", &calibration, sizeof(calibration))) calibrate();
#endif

    Net* net = nullptr;
    int64_t last = esp_timer_get_time(), fps_start = last;
    int frames = 0;
    uint32_t retry = 0;
    while (true) {
        const int64_t now = esp_timer_get_time();
        const uint32_t ms = static_cast<uint32_t>(now / 1000);
        int x = 0, y = 0;
        bool down = read_touch(&x, &y);
#ifdef NS_TEST
        { static int n; n++; down = (n > 5 && n < 8); x = n < 700 ? 90 : 220; y = 95; if (n == 700) game_button(game, 0); }
#endif
        game_update(game, (now - last) / 1e6f, down, x, y);
        last = now;
        if (game_take_save(game, &save)) store("kayit", &save, sizeof(save));
        if (game_take_calibrate(game)) { calibrate(); last = esp_timer_get_time(); }

        if (!game_is_host(game)) {
            if (net) { net_close(net); net = nullptr; }
            close_wifi();
        } else if (net) {
            net_poll(net, ms);
            // Sayfa indirilirken kare hızından önemli: tarayıcı çabuk açılsın
            for (int i = 0; i < 40 && !game_is_playing(game) && net_busy(net); i++) { vTaskDelay(1); net_poll(net, static_cast<uint32_t>(esp_timer_get_time() / 1000)); }
        } else if (static_cast<int32_t>(ms - retry) >= 0) {
            retry = ms + 2000;
            if (wifi_on || open_wifi()) {
                net = net_open(game, { page_start, static_cast<uint32_t>(page_end - page_start) }, { static_cast<const uint8_t*>(assets), part->size });
            }
            ESP_LOGW(TAG, "ag %d, bos bellek %u", net != nullptr, static_cast<unsigned>(esp_get_free_heap_size()));
        }

        game_prepare(game);
#ifdef NS_TEST
        { static int n; dump = ++n == 60; }
#endif
        draw_frame();
        if (++frames == 20) {
            const int64_t t = esp_timer_get_time();
            game_set_fps(game, static_cast<int>(20000000 / (t - fps_start)));
#ifdef NS_TEST
            ESP_LOGW(TAG, "%d FPS, bos bellek %u, en az %u", static_cast<int>(20000000 / (t - fps_start)), static_cast<unsigned>(esp_get_free_heap_size()), static_cast<unsigned>(esp_get_minimum_free_heap_size()));
#endif
            fps_start = t;
            frames = 0;
        }
        vTaskDelay(1);
    }
}
