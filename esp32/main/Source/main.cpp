// Nükleer Savaşı Mini - Tactility bağlantısı: ekran, dokunma, SD kart kaydı.
// Oyunun kendisi game.c içinde.
#include "game.h"
#include "net.h"

#include <app/event.h>
#include <app/paths.h>
#include <app/scheduler.h>
#include <lvgl/devices/pointer.h>
#include <lvgl/lvgl.h>
#include <lvgl/module.h>
#include <lvgl_window_manager/dialog.h>
#include <lvgl_window_manager/window_manager.h>
#include <tactility/check.h>
#include <tactility/device.h>
#include <tactility/drivers/display.h>
#include <tactility/drivers/touch.h>
#include <tactility/freertos/freertos.h>
#include <tactility/freertos/queue.h>
#include <tactility/freertos/semphr.h>
#include <tactility/freertos/task.h>
#include <tactility/module.h>
#include <tactility/preferences.h>
#ifdef ESP_PLATFORM
#include <esp_heap_caps.h>
#endif

#include <stdlib.h>

#ifdef HD_KUCUK // Tactility'nin içindeki sürüm: resimler ve sayfa flaşta
extern const uint8_t assets_start[] asm("_binary_veri_bin_start"), assets_end[] asm("_binary_veri_bin_end");
extern const uint8_t page_start[] asm("_binary_sayfa_bin_start"), page_end[] asm("_binary_sayfa_bin_end");
#endif

static const char* const APP_ID = "cipilgames.nukleersavasi";
#ifdef HD_KUCUK
static constexpr int BAND = 8; // bir seferde çizilen satır: 320 x 8 x 2 = 5 KB
#else
static constexpr int BAND = 16; // 10 KB
#endif

// Ekrana gönderme ayrı bir görevde yapılır: bir şerit yollanırken işlemci sıradaki şeridi çizer
struct Sender {
    Device* display;
    uint16_t* buffers[2];
    QueueHandle_t jobs;        // gönderilecek satır numarası (tampon = şerit sırası % 2), -1: bitir
    SemaphoreHandle_t free_buffers, finished;
};

static uint16_t* alloc_band() {
#ifdef ESP_PLATFORM
    return static_cast<uint16_t*>(heap_caps_malloc(SCR_W * BAND * 2, MALLOC_CAP_DMA | MALLOC_CAP_INTERNAL));
#else
    return static_cast<uint16_t*>(malloc(SCR_W * BAND * 2));
#endif
}

static void draw_band(Sender* s, int y) {
    display_draw_bitmap(s->display, 0, y, SCR_W, y + BAND, s->buffers[(y / BAND) & 1]);
}

static void sender_task(void* context) {
    auto* s = static_cast<Sender*>(context);
    int y = 0;
    while (xQueueReceive(s->jobs, &y, portMAX_DELAY) == pdTRUE && y >= 0) {
        draw_band(s, y);
        xSemaphoreGive(s->free_buffers);
    }
    xSemaphoreGive(s->finished);
    vTaskDelete(nullptr);
}

/** Dokunma kalibrasyonu LVGL'de durur; oyun LVGL'yi kapattığı için önce kopyasını alır */
struct Touch {
    Device* device;
    bool calibrated;
    LvglPointerCalibration cal;
    bool down;
    int x, y;
    TickType_t seen;
};

static int scale(int v, int from, int to, int size) {
    if (to > from) v = (v - from) * (size - 1) / (to - from);
    return v < 0 ? 0 : v >= size ? size - 1 : v;
}

static bool read_point(Touch* t, int* x, int* y) {
    uint16_t rx = 0, ry = 0;
    uint8_t count = 0;
    if (touch_read_data(t->device, 0) != ERROR_NONE) return false;
    if (!touch_get_touched_points(t->device, &rx, &ry, nullptr, &count, 1) || count == 0) return false;
    *x = t->calibrated ? scale(rx, t->cal.x_min, t->cal.x_max, SCR_W) : scale(rx, 0, SCR_W - 1, SCR_W);
    *y = t->calibrated ? scale(ry, t->cal.y_min, t->cal.y_max, SCR_H) : scale(ry, 0, SCR_H - 1, SCR_H);
    return true;
}

/** Okuma bir an kaçarsa parmak kalkmış sayılmaz: çubuk ve düğmeler bırakılmasın */
static bool read_touch(Touch* t, int* x, int* y) {
    const TickType_t now = xTaskGetTickCount();
    if (read_point(t, &t->x, &t->y)) { t->down = true; t->seen = now; }
    else if (now - t->seen > pdMS_TO_TICKS(60)) t->down = false;
    *x = t->x;
    *y = t->y;
    return t->down;
}

static void load(SaveData* save) {
    char path[160];
    if (app_paths_get_user_data_path(APP_ID, "kayit.properties", path, sizeof(path)) != ERROR_NONE) return;
    if (Preferences* p = preferences_open(path)) {
        preferences_opt_int32(p, "basarim", &save->achievements);
        preferences_opt_int32(p, "galibiyet", &save->wins);
        preferences_opt_int32(p, "rekor", &save->best_kills);
        preferences_opt_int32(p, "haritalar", &save->maps_won);
        preferences_close(p);
    }
}

static void store(const SaveData* save) {
    char path[160];
    if (app_paths_get_user_data_path(APP_ID, "kayit.properties", path, sizeof(path)) != ERROR_NONE) return;
    if (Preferences* p = preferences_open(path)) {
        preferences_put_int32(p, "basarim", save->achievements);
        preferences_put_int32(p, "galibiyet", save->wins);
        preferences_put_int32(p, "rekor", save->best_kills);
        preferences_put_int32(p, "haritalar", save->maps_won);
        preferences_close(p);
    }
}

static void show_error(const char* message) {
    struct State { TaskEventGroup group {}; uint32_t closed = 0; } state;
    task_event_group_construct(&state.group);
    check(task_event_group_claim_bit(&state.group, &state.closed) == ERROR_NONE);
    AppEventSubscription events {};
    check(app_event_subscribe(&events, &state.group) == ERROR_NONE);
    const AppInstanceId id = app_scheduler_current_app_id();
    WindowId window = 0;
    const bool opened = window_manager_open(id, &state.group, &window, nullptr) == ERROR_NONE;
    const char* const buttons[] = { "Tamam" };
    bool done = !opened || window_manager_alert_dialog(id, "Nükleer Savaşı", message, buttons, 1, [](int32_t, void* data) {
        auto* s = static_cast<State*>(data);
        task_event_group_signal(&s->group, s->closed);
    }, &state) != ERROR_NONE;
    while (!done) {
        uint32_t flags = 0;
        task_event_group_wait_any(&state.group, &flags, portMAX_DELAY);
        WindowContent content {};
        if (window_manager_begin(window, &content)) window_manager_end(window);
        done = (flags & state.closed) != 0;
        AppEvent event {};
        while (app_event_poll(&events, &event) == ERROR_NONE) if (event.type == APP_EVENT_CLOSE) done = true;
    }
    if (opened) window_manager_close(window);
    app_event_unsubscribe(&events);
    task_event_group_release_bit(&state.group, state.closed);
    task_event_group_destruct(&state.group);
}

/** Oyun döngüsü. Bellek yetmezse false döner. */
static bool run(Sender* s, Touch* touch, bool swapped) {
    SaveData save {};
    load(&save);
#ifdef HD_KUCUK
    game_set_assets(assets_start);
#endif
    s->buffers[0] = alloc_band();
    s->buffers[1] = alloc_band();
    Game* game = game_create(&save, xTaskGetTickCount() * 2654435761u, swapped);
    s->jobs = xQueueCreate(2, sizeof(int));
    s->free_buffers = xSemaphoreCreateCounting(2, 2);
    s->finished = xSemaphoreCreateBinary();
    const bool ok = s->buffers[0] && s->buffers[1] && game && s->jobs && s->free_buffers && s->finished
        && xTaskCreate(sender_task, "nukleer_ekran", 3072, s, uxTaskPriorityGet(nullptr) + 1, nullptr) == pdPASS;

    if (ok) {
        TaskEventGroup group {};
        task_event_group_construct(&group);
        AppEventSubscription events {};
        check(app_event_subscribe(&events, &group) == ERROR_NONE);

        bool closing = false;
        TickType_t last = xTaskGetTickCount(), fps_start = last;
        int frames = 0;
        Net* net = nullptr;
        TickType_t net_retry = last;
#ifndef HD_KUCUK
        char page[160];
        const bool has_page = app_paths_get_assets_path(APP_ID, "oyun.html.gz", page, sizeof(page)) == ERROR_NONE;
#endif
        while (!closing && !game_wants_exit(game)) {
            AppEvent event {};
            while (app_event_poll(&events, &event) == ERROR_NONE) if (event.type == APP_EVENT_CLOSE) closing = true;

            const TickType_t now = xTaskGetTickCount();
            const float dt = (now - last) / static_cast<float>(configTICK_RATE_HZ);
            last = now;
            int x = 0, y = 0;
            const bool down = read_touch(touch, &x, &y);
            game_update(game, dt, down, x, y);
            if (game_take_save(game, &save)) store(&save);

            if (!game_is_host(game)) { net_close(net); net = nullptr; }
            else if (net) net_poll(net, now * portTICK_PERIOD_MS);
            else if (static_cast<int32_t>(now - net_retry) >= 0) {
                net_retry = now + pdMS_TO_TICKS(2000);
#ifdef HD_KUCUK
                net = net_open(game, { page_start, static_cast<uint32_t>(page_end - page_start) }, { assets_start, static_cast<uint32_t>(assets_end - assets_start) });
#else
                if (has_page) net = net_open(game, page);
#endif
            }

            game_prepare(game);
            for (int row = 0; row < SCR_H; row += BAND) {
                xSemaphoreTake(s->free_buffers, portMAX_DELAY);
                game_render(game, s->buffers[(row / BAND) & 1], row, row + BAND);
                xQueueSend(s->jobs, &row, portMAX_DELAY);
            }
            if (++frames == 20) {
                game_set_fps(game, static_cast<int>(20 * configTICK_RATE_HZ / (now - fps_start + 1)));
                frames = 0;
                fps_start = now;
            }
            vTaskDelay(1); // öteki görevlere de sıra gelsin
        }
        net_close(net);
        app_event_unsubscribe(&events);
        task_event_group_destruct(&group);

        const int stop = -1;
        xQueueSend(s->jobs, &stop, portMAX_DELAY);
        xSemaphoreTake(s->finished, portMAX_DELAY);
        vTaskDelay(pdMS_TO_TICKS(20)); // gönderme görevi tamamen kapansın, kodu birazdan bellekten silinecek
    }

    if (s->finished) vSemaphoreDelete(s->finished);
    if (s->free_buffers) vSemaphoreDelete(s->free_buffers);
    if (s->jobs) vQueueDelete(s->jobs);
    game_destroy(game);
    free(s->buffers[0]);
    free(s->buffers[1]);
    return ok;
}

#ifdef HD_KUCUK
extern "C" int nukleer_main(int, char**) {
#else
extern "C" int main(int, char**) {
#endif
    Sender sender {};
    Touch touch {};
    const char* error = nullptr;
    if (device_get_first_active_by_type(&DISPLAY_TYPE, &sender.display) != ERROR_NONE) sender.display = nullptr;
    if (device_get_first_active_by_type(&TOUCH_TYPE, &touch.device) != ERROR_NONE) touch.device = nullptr;

    if (!sender.display || !touch.device) {
        error = "Ekran veya dokunma bulunamadı.";
    } else if (display_get_resolution_x(sender.display) != SCR_W || display_get_resolution_y(sender.display) != SCR_H) {
        error = "Bu oyun 320x240 ekran için yapıldı.";
    } else {
        const DisplayColorFormat format = display_get_color_format(sender.display);
        const bool swapped = format == DISPLAY_COLOR_FORMAT_RGB565_SWAPPED || format == DISPLAY_COLOR_FORMAT_BGR565_SWAPPED;
        lvgl_lock();
        lv_indev_t* pointer = lvgl_pointer_get_default();
        touch.calibrated = pointer && lvgl_pointer_get_calibration(pointer, &touch.cal);
        lvgl_unlock();

        // Oyun ekrana doğrudan çizer: arayüz (LVGL) kapanır, belleği de oyuna kalır
        module_stop(&lvgl_module);
        if (!run(&sender, &touch, swapped)) error = "Bellek yetmedi. Kutuyu yeniden başlatıp önce oyunu aç.";
        if (!module_is_started(&lvgl_module)) module_start(&lvgl_module);
    }

    if (sender.display) device_put(sender.display);
    if (touch.device) device_put(touch.device);
    if (error) show_error(error);
    return 0;
}
