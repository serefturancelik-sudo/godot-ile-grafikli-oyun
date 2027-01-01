// Nükleer Savaşı: tek başına çalışan ESP32 yazılımı (Tactility gerekmez). Ekran, dokunma, kayıt ve Wi-Fi burada.
// Oyunun kendisi ../../main/Source/game.c ve hd.h içinde.
#include "dokunma.h"
#include "ev_agi.h"
#include "game.h"
#include "net.h"

#include <atomic>
#include <initializer_list>
#include <math.h>
#include <string.h>

#include <driver/gpio.h>
#include <driver/spi_master.h>
#include <esp_attr.h>
#include <esp_cpu_utils.h>
#include <esp_debug_helpers.h>
#include <esp_event.h>
#include <esp_heap_caps.h>
#include <esp_lcd_panel_io.h>
#include <esp_log.h>
#include <esp_mac.h>
#include <esp_netif.h>
#include <esp_partition.h>
#include <esp_private/panic_internal.h>
#include <esp_random.h>
#include <esp_rom_sys.h>
#include <esp_system.h>
#include <esp_timer.h>
#include <esp_wifi.h>
#include <freertos/FreeRTOS.h>
#include <freertos/queue.h>
#include <freertos/semphr.h>
#include <freertos/task.h>
#include <xtensa_context.h>
#include <nvs.h>
#include <nvs_flash.h>

static const char* const TAG = "nukleer";

// Kablolar (30 bacaklı ESP32 kartı)
static constexpr gpio_num_t LCD_SCK = GPIO_NUM_18, LCD_MOSI = GPIO_NUM_23, LCD_CS = GPIO_NUM_15, LCD_DC = GPIO_NUM_13, LCD_RST = GPIO_NUM_4, LCD_MISO = GPIO_NUM_19;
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

// Ekran kabloları antenin yanından geçer: hızlı saat Wi-Fi alıcısını bastırır, ağ açıkken yavaşlatılır
static constexpr int LCD_TURBO = 80000000, LCD_SAFE = 40000000, LCD_QUIET = 26666667;
static int lcd_fast = LCD_SAFE; // Wi-Fi kapalıyken kullanılan hız; ekran kaldırıyorsa açılışta LCD_TURBO olur
static int lcd_hz;
static void lcd_attach(int hz) {
    esp_lcd_panel_io_spi_config_t io = {};
    io.cs_gpio_num = LCD_CS;
    io.dc_gpio_num = LCD_DC;
    io.pclk_hz = hz;
    io.trans_queue_depth = BUFFERS;
    io.on_color_trans_done = band_sent;
    io.lcd_cmd_bits = io.lcd_param_bits = 8;
    while (esp_lcd_new_panel_io_spi(static_cast<esp_lcd_spi_bus_handle_t>(SPI3_HOST), &io, &lcd) != ESP_OK) vTaskDelay(5); // bellek bir an dolabilir
    lcd_hz = hz;
}

static void command(int cmd, std::initializer_list<uint8_t> data = {}) {
    alignas(4) uint8_t copy[16]; // DMA'nın okuyabildiği hizalı kopya: sürücü her komutta bellek ayırmasın
    memcpy(copy, data.begin(), data.size());
    while (esp_lcd_panel_io_tx_param(lcd, cmd, data.size() ? copy : nullptr, data.size()) != ESP_OK) vTaskDelay(1); // bellek bir an dolabilir
}

static void lcd_clock(int hz) { // yalnız kareler arasında çağrılır
    if (!lcd || hz == lcd_hz) return;
    command(0x00); // boş komut: sıradaki şeritlerin gönderimi bitsin
    esp_lcd_panel_io_del(lcd);
    lcd_attach(hz);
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
    bus.miso_io_num = LCD_MISO; // yalnız hız denemesinde okunur
    bus.quadwp_io_num = bus.quadhd_io_num = -1;
    bus.max_transfer_sz = SCR_W * BAND * 2 + 16;
    ESP_ERROR_CHECK(spi_bus_initialize(SPI3_HOST, &bus, SPI_DMA_CH_AUTO));
    lcd_attach(LCD_SAFE);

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

/** Ekranı hz hızında 8 satırlık rastgele desenle doldurur, sonra belleğini yavaşça geri okuyup özetini verir */
static uint32_t lcd_echo(int hz, uint32_t seed, uint32_t* buffer, bool* varied) {
    constexpr int ROWS = 8, WRITE = SCR_W * ROWS * 2, READ = SCR_W * ROWS * 3;
    uint32_t v = seed;
    for (int i = 0; i < WRITE / 4; i++) { v ^= v << 13; v ^= v >> 17; v ^= v << 5; buffer[i] = v; }
    const auto window = [] {
        command(0x2A, { 0, 0, (SCR_W - 1) >> 8, (SCR_W - 1) & 255 });
        command(0x2B, { 0, 0, 0, ROWS - 1 });
    };
    lcd_clock(hz);
    window();
    esp_lcd_panel_io_tx_param(lcd, 0x2C, buffer, WRITE);
    lcd_clock(5000000);
    window();
#ifdef NS_TEST // QEMU ekranı okuyamaz: yazılanı geri veren sahte ekran. NS_BOZUK: hızlı yazınca arada bir nokta bozulur
    memcpy(buffer + WRITE / 4, buffer, READ - WRITE);
#ifdef NS_BOZUK
    static int writes;
    if (hz == LCD_TURBO && ++writes == 9) buffer[777] ^= 4;
#endif
#else
    memset(buffer, 0, READ);
    if (esp_lcd_panel_io_rx_param(lcd, 0x2E, buffer, READ) != ESP_OK) { *varied = false; return 0; }
#endif
    uint32_t sum = 2166136261u; int different = 0;
    for (int i = 0; i < READ / 4; i++) { sum = (sum ^ buffer[i]) * 16777619u; different += i && buffer[i] != buffer[i - 1]; }
    *varied = different > READ / 8;
    return sum;
}
/** Ekran iki kat hızı kaldırıyor mu? Aynı desen yavaş ve hızlı yazılınca ekranın belleğinde birebir aynı çıkmalı. */
static bool lcd_takes_turbo() {
    uint16_t* band = nullptr;
    if (xQueueReceive(free_buffers, &band, 0) != pdTRUE) return false;
    auto* buffer = reinterpret_cast<uint32_t*>(band);
    bool a, b, again, good;
    const uint32_t one = lcd_echo(10000000, 0x1234567, buffer, &a), two = lcd_echo(10000000, 0x89ABCDE, buffer, &b);
    good = a && b && one != two && lcd_echo(10000000, 0x1234567, buffer, &again) == one; // okuma hattı çalışıyor mu
    for (int i = 0; i < 24 && good; i++) good = lcd_echo(LCD_TURBO, i & 1 ? 0x89ABCDE : 0x1234567, buffer, &again) == (i & 1 ? two : one);
    lcd_clock(LCD_SAFE);
    xQueueSend(free_buffers, &band, 0);
    return good;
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
    while (esp_lcd_panel_io_tx_color(lcd, 0x2C, buffer, SCR_W * BAND * 2) != ESP_OK) vTaskDelay(1);
#endif
    xSemaphoreGive(lcd_lock);
}

// ---- Çizim: iki çekirdek şeritleri paylaşır ----------------------------------------------------
static Game* game;
static int calibration_step = -1; // -1: oyun, 0-2: dokunma ayarı
static WifiScreen* wifi_screen;   // doluysa oyun yerine Wi-Fi ekranı çizilir
static std::atomic<int> next_row;
static TaskHandle_t helper, main_task;

static void draw_bands() {
    int y;
    while ((y = next_row.fetch_add(BAND)) < SCR_H) {
        uint16_t* buffer;
        xQueueReceive(free_buffers, &buffer, portMAX_DELAY);
        if (calibration_step >= 0) game_render_calibration(game, buffer, y, y + BAND, calibration_step);
        else if (wifi_screen) game_render_wifi(game, buffer, y, y + BAND, wifi_screen);
        else game_render(game, buffer, y, y + BAND);
        send_band(y, buffer);
    }
}

static struct { void (*run)(void*, int, int); void* data; int from, to; } half_job;
static void helper_task(void*) {
    while (true) {
        ulTaskNotifyTake(pdTRUE, portMAX_DELAY);
        if (half_job.run) half_job.run(half_job.data, half_job.from, half_job.to);
        else draw_bands();
        xTaskNotifyGive(main_task);
    }
}

static void split_job(void (*run)(void*, int, int), void* data, int count) {
    half_job = { run, data, count / 2, count };
    xTaskNotifyGive(helper);
    run(data, 0, count / 2);
    ulTaskNotifyTake(pdTRUE, portMAX_DELAY);
    half_job.run = nullptr;
}

static void draw_frame() {
    next_row = 0;
    xTaskNotifyGive(helper);
    draw_bands();
    ulTaskNotifyTake(pdTRUE, portMAX_DELAY);
#ifdef NS_SIM
    dump = false;
#endif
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

static TouchFilter touch;
static bool read_raw(int* x, int* y) {
    const auto now = [] { return static_cast<uint32_t>(esp_timer_get_time() / 1000); };
    gpio_set_level(TOUCH_CS, 0);
    touch.update(touch_command, now());
    if (touch.waiting()) { // yeni dokunuş: hemen bir daha bak, kısa dokunuş kaçmasın
        esp_rom_delay_us(3000);
        touch.update(touch_command, now());
    }
    gpio_set_level(TOUCH_CS, 1);
    *x = touch.x;
    *y = touch.y;
    return touch.down;
}

#ifdef NS_SIM
bool sim_touch(int* x, int* y, bool* dump); // testler/sahte_wifi.cpp
#endif
static bool read_touch(int* x, int* y) {
#ifdef NS_SIM
    return sim_touch(x, y, &dump);
#endif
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
    for (int attempt = 1;; attempt++) {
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
        // Her eksen çoğunlukla tek ham eksene bağlı olmalı, oranı da panele uymalı; yoksa bir hedef kaçmıştır
        bool good = true;
        for (const float* c : { calibration.x, calibration.y }) {
            const float big = fmaxf(fabsf(c[0]), fabsf(c[1])), small = fminf(fabsf(c[0]), fabsf(c[1]));
            const float want = c == calibration.x ? 320 / 3500.0f : 240 / 3500.0f;
            if (small > big * 0.2f || big < want * 0.7f || big > want * 1.6f) good = false;
        }
        if (!good && attempt < 3) continue; // üçüncüde yine tutmazsa olduğu gibi kabul et: ekran bu sayfada kilitlenmesin
        if (good) store("dokunma2", &calibration, sizeof(calibration));
        calibration_step = -1;
        return;
    }
}

// ---- Wi-Fi: evdeki ağa bağlanır; ağ seçilmediyse kutu kendi ağını açar. Yalnız gerektiğinde açıktır ----
static char wifi_name[16], wifi_password[12];
static struct Home { uint8_t mode; char ssid[33], password[65]; } home; // mode 0: sorulmadı, 1: kayıtlı ağlar, 2: kutunun kendi ağı
static constexpr int KNOWN_MAX = 4;
static WifiSaved known[KNOWN_MAX];              // kayıtlı ağlar, en son kullanılan başta; boş ad: yer boş
static struct Spot { char ssid[33], password[65]; uint8_t bssid[6], channel; int8_t rssi; } spots[KNOWN_MAX]; // şu an yakında olanlar
static int spot_count, spot_at;
static bool none_near;                          // kayıtlı ağların hiçbiri yakında değil: menü açılır
static bool wifi_on, wifi_ready;
static std::atomic<bool> home_linked, home_wanted;
static std::atomic<int> home_reason;           // son kopma nedeni (WIFI_REASON_...)
static std::atomic<bool> home_joined;          // modeme bağlandı, adres bekleniyor
static std::atomic<uint32_t> home_joined_ms;
static esp_netif_t* home_net;
static AddressSearch search;                   // modem adres vermeyince kutu kendisi seçer (ev_agi.h)
static struct LastIp { char ssid[33]; esp_netif_ip_info_t ip; } last_ip; // modemin en son verdiği adres
static int seen_heard;
static std::atomic<int> seen_code;                          // modeme girilip adres alınamadıysa nerede kalındığı
static int64_t home_try;
static int home_way;
static char target_ssid[33], target_password[65];
static uint8_t target_bssid[6], target_channel; // kanal 0: modemin yeri bilinmiyor
static int target_rssi;                         // ekrana yazılır, 0: hiç duyulmadı
static bool own_now; // ev ağı olmadı: yeniden başlayana ya da ağ seçilene kadar kutunun kendi ağı kullanılır

static void wifi_event(void*, esp_event_base_t base, int32_t id, void* data) {
    if (base == IP_EVENT) { home_linked = true; return; }
    if (id == WIFI_EVENT_STA_CONNECTED) { home_joined_ms = static_cast<uint32_t>(esp_timer_get_time() / 1000); home_joined = true; return; }
    if (id != WIFI_EVENT_STA_DISCONNECTED) return;
    const bool dropped = home_joined && !home_linked;
    home_linked = home_joined = false;
    if (!home_wanted) return; // bağlantıyı kutunun kendisi kesti
    home_reason = static_cast<wifi_event_sta_disconnected_t*>(data)->reason;
    if (dropped) seen_code = 3000 + home_reason; // adres beklerken modem kutuyu attı
    esp_wifi_connect();
}
static bool start_wifi(wifi_mode_t mode) {
    if (!wifi_ready) {
        if (esp_netif_init() != ESP_OK || esp_event_loop_create_default() != ESP_OK || !esp_netif_create_default_wifi_ap() || !(home_net = esp_netif_create_default_wifi_sta())) return false;
        esp_event_handler_register(WIFI_EVENT, WIFI_EVENT_STA_CONNECTED, wifi_event, nullptr);
        esp_event_handler_register(WIFI_EVENT, WIFI_EVENT_STA_DISCONNECTED, wifi_event, nullptr);
        esp_event_handler_register(IP_EVENT, IP_EVENT_STA_GOT_IP, wifi_event, nullptr);
        wifi_ready = true;
    }
    lcd_clock(LCD_QUIET);
    wifi_init_config_t init = WIFI_INIT_CONFIG_DEFAULT();
    if (mode == WIFI_MODE_STA) init.ampdu_rx_enable = init.ampdu_tx_enable = 0; // paket birleştirme yok: oyun az veri yollar, zayıf ağda tek tek gitsin
    if (esp_wifi_init(&init) != ESP_OK) { esp_wifi_deinit(); return false; }
    wifi_config_t config = {};
    strcpy(reinterpret_cast<char*>(config.ap.ssid), wifi_name);
    strcpy(reinterpret_cast<char*>(config.ap.password), wifi_password);
    config.ap.max_connection = 4;
    config.ap.channel = 6;
    config.ap.authmode = WIFI_AUTH_WPA2_PSK;
    if (esp_wifi_set_mode(mode) != ESP_OK || (mode == WIFI_MODE_AP && esp_wifi_set_config(WIFI_IF_AP, &config) != ESP_OK) || esp_wifi_start() != ESP_OK) { esp_wifi_deinit(); return false; }
    // Kutunun kendi ağı 11 dBm (tablet yanında), modem için home_connect sırayla üç güç dener
    esp_wifi_set_max_tx_power(mode == WIFI_MODE_AP ? 44 : 60);
    esp_wifi_set_country_code("TR", true); // 12 ve 13. kanallar da açık
    if (mode == WIFI_MODE_STA) esp_wifi_set_ps(WIFI_PS_NONE); // uyku açıkken paketler 100 ms gecikir
    wifi_on = true;
    return true;
}
/** Modemi adıyla arar, en güçlüsünün kanalını ve kimliğini saklar. Uzun dinler: zayıf ağ tek geçişte kaçabilir */
static void find_home() {
    target_channel = 0;
    for (int pass = 0; pass < 2 && !target_channel; pass++) {
        wifi_scan_config_t c = {};
        c.ssid = reinterpret_cast<uint8_t*>(target_ssid);
        c.show_hidden = true;
        c.scan_time.active.min = 150;
        c.scan_time.active.max = 300;
        wifi_ap_record_t found[4];
        uint16_t n = 4;
        if (esp_wifi_scan_start(&c, true) != ESP_OK || esp_wifi_scan_get_ap_records(&n, found) != ESP_OK || n == 0) continue;
        target_channel = found[0].primary; // güçlüden zayıfa gelir
        target_rssi = found[0].rssi;
        memcpy(target_bssid, found[0].bssid, sizeof(target_bssid));
    }
}
/** Çevreyi tarar, kayıtlı ağlardan yakında olanları güçlüden zayıfa dizer */
static wifi_ap_record_t found[WIFI_MAX];
static void find_known() {
    spot_count = spot_at = 0;
    for (int pass = 0; pass < 2 && !spot_count; pass++) {
        wifi_scan_config_t c = {};
        c.scan_time.active.min = 120;
        c.scan_time.active.max = 250;
        uint16_t n = WIFI_MAX;
        if (esp_wifi_scan_start(&c, true) != ESP_OK || esp_wifi_scan_get_ap_records(&n, found) != ESP_OK) continue;
        bool used[KNOWN_MAX] = {};
        for (int i = 0; i < n; i++) for (int k = 0; k < KNOWN_MAX; k++) {
            const char* name = reinterpret_cast<const char*>(found[i].ssid);
            if (used[k] || !wifi_same(known[k].ssid, name)) continue;
            used[k] = true;
            Spot& s = spots[spot_count++];
            snprintf(s.ssid, sizeof(s.ssid), "%s", name);
            strcpy(s.password, known[k].password);
            memcpy(s.bssid, found[i].bssid, sizeof(s.bssid));
            s.channel = found[i].primary;
            s.rssi = found[i].rssi;
            break;
        }
    }
}
static void remember(const char* ssid, const char* password) {
    WifiSaved w = {};
    snprintf(w.ssid, sizeof(w.ssid), "%s", ssid);
    snprintf(w.password, sizeof(w.password), "%s", password);
    int at = 0; // aynı ağ varsa onun, yoksa en eskinin yerine
    while (at < KNOWN_MAX - 1 && strcmp(known[at].ssid, ssid) != 0) at++;
    memmove(known + 1, known, sizeof(WifiSaved) * at);
    known[0] = w;
    store("aglar", known, sizeof(known));
}
/** ssid'in kaydını, boşsa bütün ağları siler. Flaşta silinen kaydın eski hâli kalabildiği için bölüm boşaltılıp yeniden yazılır */
static void forget(const char* ssid) {
    int n = 0;
    for (int i = 0; i < KNOWN_MAX; i++) if (*ssid && *known[i].ssid && !wifi_same(known[i].ssid, ssid)) { if (n != i) known[n] = known[i]; n++; }
    memset(known + n, 0, sizeof(WifiSaved) * (KNOWN_MAX - n));
    memset(spots, 0, sizeof(spots));
    memset(target_password, 0, sizeof(target_password));
    spot_count = 0;
    home = {};
    home.mode = n ? 1 : 0;
    if (!n) last_ip = {};
    SaveData save;
    const bool saved = load("kayit", &save, sizeof(save));
    Calibration touch;
    const bool calibrated = load("dokunma2", &touch, sizeof(touch));
    nvs_close(storage);
    nvs_flash_deinit();
    nvs_flash_erase();
    if (nvs_flash_init() != ESP_OK || nvs_open("nukleer", NVS_READWRITE, &storage) != ESP_OK) return;
    store("aglar", known, sizeof(known));
    store("ev", &home, sizeof(home));
    store("ip", &last_ip, sizeof(last_ip));
    store("ag", wifi_password, sizeof(wifi_password));
    if (calibrated) store("dokunma2", &touch, sizeof(touch));
    if (saved) store("kayit", &save, sizeof(save));
}
/** Her modem aynı ayarla anlaşmaz: 0 normal, 1 WPA3 ve korumalı çerçeve kapalı, 2 ayrıca eski ve sağlam 11b/g hızları */
static bool home_connect(int way) {
    const bool again = home_wanted;
    home_wanted = false;
    esp_wifi_disconnect();
    vTaskDelay(pdMS_TO_TICKS(way || again ? 200 : 20));
    if (way == 1) { // modem kutunun eski kaydında takıldıysa: ikinci bir MAC adresiyle yeni cihaz gibi gir
        uint8_t mac[6] = {};
        esp_read_mac(mac, ESP_MAC_WIFI_STA);
        mac[0] |= 2;
        esp_wifi_stop();
        esp_wifi_set_mac(WIFI_IF_STA, mac);
        esp_wifi_start();
        esp_wifi_set_ps(WIFI_PS_NONE);
    }
    if (way || !target_channel) find_home();
    wifi_config_t config = {};
    memcpy(config.sta.ssid, target_ssid, strlen(target_ssid));
    memcpy(config.sta.password, target_password, strlen(target_password));
    config.sta.scan_method = target_channel ? WIFI_FAST_SCAN : WIFI_ALL_CHANNEL_SCAN;
    if (target_channel) { // doğrudan o modemin kanalına git
        config.sta.channel = target_channel;
        config.sta.bssid_set = true;
        memcpy(config.sta.bssid, target_bssid, sizeof(target_bssid));
    }
    config.sta.sort_method = WIFI_CONNECT_AP_BY_SIGNAL;
    config.sta.threshold.authmode = *target_password ? WIFI_AUTH_WPA_PSK : WIFI_AUTH_OPEN;
    config.sta.sae_pwe_h2e = WPA3_SAE_PWE_BOTH;
    config.sta.threshold.rssi = -127; // ne kadar zayıf olursa olsun dene
    config.sta.failure_retry_cnt = 5;
    config.sta.disable_wpa3_compatible_mode = way > 0;
    if (esp_wifi_set_config(WIFI_IF_STA, &config) != ESP_OK) return false;
    if (way) esp_wifi_disable_pmf_config(WIFI_IF_STA);
    esp_wifi_set_protocol(WIFI_IF_STA, WIFI_PROTOCOL_11B | WIFI_PROTOCOL_11G | (way < 2 ? WIFI_PROTOCOL_11N : 0));
    esp_wifi_set_bandwidth(WIFI_IF_STA, WIFI_BW20); // dar kanal, zayıf sinyalde daha sağlam
    // Küçük USB kaynağında tam güç veri paketlerini bozabilir: sırayla 15, 19,5 ve 11 dBm denenir
    static constexpr int8_t POWER[3] = { 60, 78, 44 };
    esp_wifi_set_max_tx_power(way == 1 && esp_reset_reason() == ESP_RST_BROWNOUT ? 52 : POWER[way]);
    esp_netif_dhcpc_start(home_net); // önceki denemede kendi adresini seçmiş olabilir
    heard_count = 0;
    search = {};
    home_linked = home_joined = false;
    home_try = esp_timer_get_time();
    home_wanted = true;
    return esp_wifi_connect() == ESP_OK;
}
static bool join_spot(int way) {
    const Spot& s = spots[spot_at];
    strcpy(target_ssid, s.ssid);
    strcpy(target_password, s.password);
    memcpy(target_bssid, s.bssid, sizeof(target_bssid));
    target_channel = s.channel;
    target_rssi = s.rssi;
    return home_connect(way);
}
static bool join_home(const char* ssid, const char* password) {
    spot_count = seen_heard = 0;
    seen_code = 0;
    if (strcmp(ssid, target_ssid) != 0) { target_channel = 0; target_rssi = 0; }
    strcpy(target_ssid, ssid);
    strcpy(target_password, password);
    home_reason = 0;
    home_way = 0;
    return home_connect(0);
}
/** Sürekli çağrılır: bağlantı kurulamadıysa sıradaki ağı, hepsi denendiyse sıradaki ayarı dener */
static void show_wifi();
static void push_home() {
    const int64_t now = esp_timer_get_time();
    if (!home_wanted || home_linked) {
        home_try = now;
        if (home_linked && !search.own) { // modemin verdiği adresi sakla
            LastIp got = {};
            strcpy(got.ssid, target_ssid);
            if (esp_netif_get_ip_info(home_net, &got.ip) == ESP_OK && got.ip.ip.addr && memcmp(&got, &last_ip, sizeof(got)) != 0) { last_ip = got; store("ip", &last_ip, sizeof(last_ip)); }
        }
        return;
    }
    const uint32_t joined_for = home_joined ? static_cast<uint32_t>(now / 1000) - home_joined_ms : 0;
    if (home_joined) {
        LastIp next = {};
        strcpy(next.ssid, target_ssid);
        if (strcmp(last_ip.ssid, target_ssid) == 0) next.ip = last_ip.ip;
        uint8_t mac[6] = {};
        esp_read_mac(mac, ESP_MAC_WIFI_STA);
        search_address(home_net, &search, joined_for, &next.ip, mac[5]);
        if (next.ip.ip.addr && memcmp(&next, &last_ip, sizeof(next)) != 0) { last_ip = next; store("ip", &last_ip, sizeof(last_ip)); } // teklif de saklanır
        if (!home_linked) seen_code = (search.tried ? 2000 : 1000) + dhcp_step(home_net); // 1000: modeme girildi, adres bekleniyor, 2000: kendi adresini de bulamadı, 3000+neden: modem attı
        if (heard_count > seen_heard) seen_heard = heard_count;
    }
    if (home_joined ? joined_for < 20000 : now - home_try < 11000000) return;
    if (spot_count && ++spot_at < spot_count) { join_spot(home_way); show_wifi(); return; }
    home_way = (home_way + 1) % 3;
    spot_at = 0;
    if (spot_count) { join_spot(home_way); show_wifi(); } else home_connect(home_way);
}
static bool use_home() { return home.mode == 1 && !own_now; }
static bool bad_password() {
    const int r = home_reason;
    return !home_joined && (r == WIFI_REASON_4WAY_HANDSHAKE_TIMEOUT || r == WIFI_REASON_HANDSHAKE_TIMEOUT || r == WIFI_REASON_AUTH_FAIL);
}
/** Odada kodun altında yazan açıklama */
static const char* home_problem() {
    static char text[96];
    const int code = seen_code ? seen_code.load() : home_reason.load();
    if (own_now) snprintf(text, sizeof(text), "EV AĞI OLMADI (%d/%d/%d). TABLETİ BU AĞA BAĞLA", code, -target_rssi, seen_heard);
    else if (!use_home()) return "TABLETİ BU AĞA BAĞLA, SONRA KODU YAZ";
    else if (code) snprintf(text, sizeof(text), "BİRAZ BEKLE, YENİDEN DENENİYOR (%d/%d/%d)", code, -target_rssi, seen_heard);
    else return "BİRAZ BEKLE";
    return text;
}
static bool open_wifi() {
    if (!use_home()) return start_wifi(WIFI_MODE_AP);
    game_set_wifi_note("YAKINDAKİ AĞLAR TARANIYOR");
    game_prepare(game);
    draw_frame();
    if (!start_wifi(WIFI_MODE_STA)) return false;
    find_known();
    none_near = !spot_count;
    seen_heard = home_way = 0;
    seen_code = 0;
    home_reason = 0;
    return !none_near && join_spot(0);
}
static void close_wifi() {
    home_wanted = false;
    home_linked = false;
    if (!wifi_on) return;
    esp_wifi_stop();
    esp_wifi_deinit();
    wifi_on = false;
    lcd_clock(lcd_fast);
}

static void show_wifi() {
    if (use_home()) game_set_wifi(*target_ssid ? target_ssid : known[0].ssid, "");
    else game_set_wifi(wifi_name, wifi_password);
}
static void scan(WifiScreen* u) {
    u->busy = true;
    u->message = "AĞLAR TARANIYOR...";
    u->count = u->page = 0;
    draw_frame();
    uint16_t n = WIFI_MAX;
    home_wanted = false;
    esp_wifi_disconnect();
    if (esp_wifi_scan_start(nullptr, true) != ESP_OK || esp_wifi_scan_get_ap_records(&n, found) != ESP_OK) n = 0;
    for (int i = 0; i < n; i++) { // güçlüden zayıfa gelir; aynı ad bir kez, gizli ağlar hiç
        const char* name = reinterpret_cast<const char*>(found[i].ssid);
        bool seen = !*name;
        for (int k = 0; k < u->count; k++) seen |= strcmp(u->nets[k].ssid, name) == 0;
        if (seen) continue;
        WifiNet& w = u->nets[u->count++];
        snprintf(w.ssid, sizeof(w.ssid), "%s", name);
        w.rssi = found[i].rssi;
        w.locked = found[i].authmode != WIFI_AUTH_OPEN;
    }
    u->busy = false;
    u->message = "";
}
/** Ağ listesi ve şifre: bağlanınca ağ kaydedilir */
static void wifi_menu(const char* message) {
    close_wifi();
    auto* u = static_cast<WifiScreen*>(calloc(1, sizeof(WifiScreen)));
    if (!u) return;
    u->message = "";
    u->saved = known;
    u->saved_count = KNOWN_MAX;
    wifi_screen = u;
    if (!start_wifi(WIFI_MODE_STA)) message = "WI-FI AÇILAMADI, YENİDEN TARA"; else scan(u);
    u->message = message;
    int tries = 0;
    while (true) {
        int x = 0, y = 0;
        const bool down = read_touch(&x, &y);
        const int job = wifi_screen_touch(u, down, x, y);
        if (job == WIFI_SKIP) { home.mode = *known[0].ssid ? 1 : 2; own_now = *known[0].ssid; break; } // kayıtlı ağ varsa kutu açılınca yine aranır
        if (job == WIFI_FORGET) forget(u->ssid);
        else if (job == WIFI_FORGET_ALL) { forget(""); u->message = "ŞİFRELER SİLİNDİ, AĞINI SEÇ"; }
        else if (job != WIFI_NOTHING && !wifi_on && !start_wifi(WIFI_MODE_STA)) { u->message = "WI-FI AÇILAMADI, YENİDEN TARA"; }
        else if (job == WIFI_SCAN) scan(u);
        else if (job == WIFI_CONNECT) {
            u->busy = true;
            u->message = "BAĞLANIYOR...";
            draw_frame();
            join_home(u->ssid, u->password);
            const int64_t end = esp_timer_get_time() + 60000000;
            while (!home_linked && esp_timer_get_time() < end) {
                push_home();
                vTaskDelay(pdMS_TO_TICKS(100));
            }
            u->busy = false;
            const bool wrong = !home_linked && bad_password() && ++tries < 2;
            if (!wrong) { // bağlandı ya da ağ olmuyor: ağ yine kaydedilir, olmadıysa bu seferlik kutunun kendi ağı açılır
                own_now = !home_linked;
                home.mode = 1;
                remember(u->ssid, u->password);
                break;
            }
            u->message = "ŞİFREYİ KONTROL ET";
            home_wanted = false;
            esp_wifi_disconnect();
            u->typing = true;
        }
        draw_frame();
        vTaskDelay(1);
    }
    store("ev", &home, sizeof(home));
    show_wifi();
    wifi_screen = nullptr;
    free(u);
    if (!home_linked) close_wifi(); // ev ağına bağlıysa öyle kalır, oda hemen açılır
}

/** Yükleme dosyasına eklenmiş ağlar (araclar/ag_ekle.py): kayda alınır, şifreler o bölümden silinir */
static void take_given_networks() {
    const esp_partition_t* p = esp_partition_find_first(ESP_PARTITION_TYPE_DATA, static_cast<esp_partition_subtype_t>(0x41), "ayar");
    struct { char magic[4]; WifiSaved nets[KNOWN_MAX]; } given;
    if (!p || esp_partition_read(p, 0, &given, sizeof(given)) != ESP_OK || memcmp(given.magic, "NSW1", 4) != 0) return;
    for (int i = KNOWN_MAX - 1; i >= 0; i--) {
        WifiSaved& w = given.nets[i];
        w.ssid[32] = w.password[64] = 0;
        if (*w.ssid) remember(w.ssid, w.password);
    }
    home.mode = 1;
    store("ev", &home, sizeof(home));
    esp_partition_erase_range(p, 0, p->erase_size);
}

extern const uint8_t page_start[] asm("_binary_sayfa_bin_start"), page_end[] asm("_binary_sayfa_bin_end");

// ---- Çökme kaydı: neden kapandığı yeniden açılınca menünün altında yazar -----------------------
struct Crash { uint32_t magic, pc[6]; };
static RTC_NOINIT_ATTR Crash crash;
extern "C" void __real_esp_panic_handler(panic_info_t* info);
extern "C" void IRAM_ATTR __wrap_esp_panic_handler(panic_info_t* info) {
    const auto* f = static_cast<const XtExcFrame*>(info->frame);
    if (f) {
        esp_backtrace_frame_t t = {};
        t.pc = f->pc; t.sp = f->a1; t.next_pc = f->a0;
        for (uint32_t& pc : crash.pc) { pc = esp_cpu_process_stack_pc(t.pc); if (!esp_backtrace_get_next_frame(&t)) t.pc = 0; }
        crash.magic = 0x4E534331;
    }
    __real_esp_panic_handler(info);
}
static const char* why_restarted() {
    static char text[72];
    const esp_reset_reason_t r = esp_reset_reason();
    if (r == ESP_RST_BROWNOUT) return "GÜÇ YETMEDİ: USB KABLOSUNU VEYA ADAPTÖRÜ DEĞİŞTİR";
    if (r != ESP_RST_PANIC && r != ESP_RST_INT_WDT && r != ESP_RST_TASK_WDT && r != ESP_RST_WDT) return "";
    if (crash.magic == 0x4E534331) { // adreslerin son 6 hanesi; başları hep 0x40
        int n = snprintf(text, sizeof(text), "HATA %d:", r);
        for (const uint32_t pc : crash.pc) n += snprintf(text + n, sizeof(text) - n, " %06X", static_cast<unsigned>(pc & 0xFFFFFF));
    }
    else snprintf(text, sizeof(text), "HATA %d", r);
    crash.magic = 0;
    return text;
}

extern "C" void app_main() {
    game_set_note(why_restarted());
    esp_err_t e = nvs_flash_init();
    if (e == ESP_OK && nvs_open("nukleer", NVS_READONLY, &storage) == ESP_OK) nvs_close(storage);
    else { nvs_flash_deinit(); nvs_flash_erase(); e = nvs_flash_init(); } // ilk kurulum: önceki yazılımın kayıtları yer kaplamasın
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
    if (!load("ev", &home, sizeof(home))) home = {};
    if (!load("ip", &last_ip, sizeof(last_ip))) last_ip = {};
    if (!load("aglar", known, sizeof(known))) {
        memset(known, 0, sizeof(known));
        if (home.mode == 1 && *home.ssid) remember(home.ssid, home.password); // 3.5 ve öncesinin tek kaydı
    }
    take_given_networks();
#ifdef NS_TEST
    if (strcmp(known[0].ssid, "SilBeni") == 0) forget("");
#endif
    show_wifi();

    SaveData save = {};
    load("kayit", &save, sizeof(save));
    game = game_create(&save, esp_random(), true);
    main_task = xTaskGetCurrentTaskHandle();
    if (!game || !open_display() || xTaskCreatePinnedToCore(helper_task, "cizim", 6144, nullptr, 2, &helper, 1) != pdPASS) {
        ESP_LOGE(TAG, "Bellek yetmedi");
        return;
    }
    vTaskPrioritySet(nullptr, 2);
    game_set_split(split_job);
    open_touch();
    uint8_t line = 0; // 0: ekran hızı denenebilir, 1: deneme sürüyor, 2: hep güvenli hız
    load("ekranhiz", &line, sizeof(line));
    if (line == 1) { line = 2; store("ekranhiz", &line, sizeof(line)); } // geçen deneme kutuyu kapattı, bir daha deneme
    if (line == 0) {
        const uint8_t trying = 1;
        uint8_t tried = 0;
        load("denendi", &tried, sizeof(tried));
        if (!tried) store("ekranhiz", &trying, sizeof(trying));
        // Deneme takılırsa kutu kilitli kalmasın: 3 saniyede yeniden başlar, kayıttaki 1 yüzünden bir daha denemez
        esp_timer_handle_t guard;
        esp_timer_create_args_t args = {};
        args.callback = [](void*) {
            const uint8_t never = 2;
            store("ekranhiz", &never, sizeof(never));
            esp_restart();
        };
        ESP_ERROR_CHECK(esp_timer_create(&args, &guard));
        esp_timer_start_once(guard, 3000000);
        if (lcd_takes_turbo()) lcd_fast = LCD_TURBO;
        esp_timer_stop(guard);
        esp_timer_delete(guard);
        if (!tried) { tried = 1; store("denendi", &tried, sizeof(tried)); store("ekranhiz", &line, sizeof(line)); }
        lcd_clock(lcd_fast);
    }
    ESP_LOGW(TAG, "ekran hatti %d MHz", lcd_hz / 1000000);
    draw_frame();
    command(0x29); // ilk resim hazır, ekranı aç
#ifndef NS_TEST
    bool held = true; // açılışta parmak basılıysa dokunma ayarı yeniden yapılır
    for (int i = 0, x, y; i < 8; i++) { if (!read_raw(&x, &y) && i > 2) held = false; vTaskDelay(pdMS_TO_TICKS(25)); }
    if (!load("dokunma2", &calibration, sizeof(calibration)) || held) {
        if (held && lcd_fast != LCD_SAFE) { // görüntü bozuksa çıkış yolu: bundan sonra hep güvenli hız
            line = 2;
            store("ekranhiz", &line, sizeof(line));
            lcd_clock(lcd_fast = LCD_SAFE);
        }
        calibrate();
    }
#endif
#if !defined(NS_TEST) || defined(NS_SIM)
    if (home.mode == 0) wifi_menu(""); // ilk açılış
#endif

    Net* net = nullptr;
    int64_t last = esp_timer_get_time(), fps_start = last;
    int frames = 0;
    uint32_t retry = 0, alone = 0;
    while (true) {
        const int64_t now = esp_timer_get_time();
        const uint32_t ms = static_cast<uint32_t>(now / 1000);
        int x = 0, y = 0;
        bool down = read_touch(&x, &y);
#if defined(NS_TEST) && !defined(NS_SIM)
        { static int n; n++; down = (n > 5 && n < 8); x = n < 700 ? 90 : 220; y = 95; if (n == 700) game_button(game, 0); }
#endif
        game_update(game, (now - last) / 1e6f, down, x, y);
        last = now;
        if (game_take_save(game, &save)) store("kayit", &save, sizeof(save));
        if (game_take_calibrate(game)) { calibrate(); last = esp_timer_get_time(); }

        const bool ask = game_take_wifi(game);
        if (!wifi_on || !use_home() || home_linked || !game_is_host(game) || game_is_playing(game)) alone = ms;
        const bool give_up = ms - alone > (seen_code || spot_count > 1 ? 90000u : 55000u);
        push_home();
        if (ask || give_up) {
            if (net) { net_close(net); net = nullptr; }
            if (ask) wifi_menu("");
            else { own_now = true; show_wifi(); close_wifi(); }
            last = esp_timer_get_time();
            retry = alone = static_cast<uint32_t>(last / 1000);
        }
        game_set_wifi_note(home_problem());
        if (!game_is_host(game)) {
            if (net) { net_close(net); net = nullptr; }
            if (!use_home() || game_is_playing(game)) close_wifi(); // tek oyunculuda Wi-Fi'ye gerek yok
        } else if (net) {
            net_poll(net, ms);
            // Sayfa indirilirken kare hızından önemli: tarayıcı çabuk açılsın
            for (int i = 0; i < 40 && !game_is_playing(game) && net_busy(net); i++) { vTaskDelay(1); net_poll(net, static_cast<uint32_t>(esp_timer_get_time() / 1000)); }
        } else if (static_cast<int32_t>(ms - retry) >= 0) {
            retry = ms + (wifi_on ? 300 : 2000);
            // Ev ağında oda, bağlantı kurulunca açılır: bellek o ana kadar Wi-Fi'ye kalır
            if ((wifi_on || open_wifi()) && (!use_home() || home_linked)) {
                net = net_open(game, { page_start, static_cast<uint32_t>(page_end - page_start) }, { static_cast<const uint8_t*>(assets), part->size });
            }
            if (none_near) {
                none_near = false;
                wifi_menu("KAYITLI AĞLAR YAKINDA YOK, AĞ SEÇ");
                last = esp_timer_get_time();
                retry = alone = static_cast<uint32_t>(last / 1000);
            }
            ESP_LOGW(TAG, "ag %d, bos bellek %u", net != nullptr, static_cast<unsigned>(esp_get_free_heap_size()));
        }

        const int64_t before = esp_timer_get_time();
        game_prepare(game);
        static int ready_us, draw_us;
        ready_us = static_cast<int>(esp_timer_get_time() - before);
#if defined(NS_TEST) && !defined(NS_SIM)
        { static int n; dump = ++n == 60; if (n > 100 && n % 50 == 0) lcd_clock(n % 100 ? LCD_SAFE : LCD_QUIET); }
#endif
        // Bağlanırken ekran neredeyse hiç, odada az çizilir: ekran hattı sustukça Wi-Fi daha iyi duyar
        static int64_t drawn;
        static bool was_down;
        const int64_t wait = !wifi_on || game_is_playing(game) ? 0 : use_home() && !home_linked ? 1500000 : 150000;
        if (down == was_down && now - drawn < wait) { vTaskDelay(pdMS_TO_TICKS(10)); continue; }
        drawn = now;
        was_down = down;
        const int64_t begin = esp_timer_get_time();
        draw_frame();
        draw_us = static_cast<int>(esp_timer_get_time() - begin);
        if (++frames == 20) {
            const int64_t t = esp_timer_get_time();
            const int fps = static_cast<int>(20000000 / (t - fps_start));
            game_set_fps(game, fps);
            if (game_is_playing(game)) { // duraklatınca görünen ölçüm: hat MHz, yumuşaklık, hazırlık ms, çizim ms
                static char text[48];
                snprintf(text, sizeof(text), "%d/%d/%d/%d", lcd_hz / 1000000, game_fine(), ready_us / 1000, draw_us / 1000);
                game_set_speed_note(text);
            }
            if (game_is_playing(game)) {
                // Çizim hattın gerisinde kalıyorsa yumuşatmayı azalt: akıcılık önce gelir
                static int slow;
                const int most = lcd_hz / (SCR_W * SCR_H * 16), enough = most * 3 / 4 < 30 ? most * 3 / 4 : 30;
                slow = fps < enough ? slow + 1 : 0;
                if (slow >= 4 && game_fine() > 0) { game_set_fine(game_fine() - 1); slow = 0; }
            }
#ifndef NS_TEST
            // Maçta modem iyi duyuluyorsa ekran hattı yavaşlatılmaz
            int signal = -100;
            if (wifi_on) {
                const bool near = game_is_playing(game) && use_home() && home_linked && esp_wifi_sta_get_rssi(&signal) == ESP_OK && signal > (lcd_hz == LCD_SAFE ? -78 : -72);
                lcd_clock(near ? LCD_SAFE : LCD_QUIET);
            }
#endif
#ifdef NS_TEST
            ESP_LOGW(TAG, "%d FPS, bos bellek %u, en az %u", static_cast<int>(20000000 / (t - fps_start)), static_cast<unsigned>(esp_get_free_heap_size()), static_cast<unsigned>(esp_get_minimum_free_heap_size()));
            ESP_LOGW(TAG, "hazirlik %d us, cizim %d us", ready_us, draw_us);
#endif
            fps_start = t;
            frames = 0;
        }
        vTaskDelay(1);
    }
}
