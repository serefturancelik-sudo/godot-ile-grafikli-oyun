// Nükleer Savaşı Mini: oyunun çekirdeği. Tactility'yi tanımaz, bu yüzden bilgisayarda da test edilebilir.
#pragma once
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum { SCR_W = 320, SCR_H = 240 };
enum { ACH_COUNT = 10, MAX_REMOTE = 3, SNAPSHOT_MAX = 300, INPUT_SIZE = 10 };

/** SD karta yazılan kalıcı bilgiler */
typedef struct {
    int32_t achievements; // her başarım bir bit
    int32_t wins;
    int32_t best_kills;
    int32_t maps_won;     // her harita bir bit
} SaveData;

typedef struct Game Game;

#ifdef HD
/** veri.bin'in adresi; game_create'ten önce verilir */
void game_set_assets(const uint8_t* data);
/** Kutunun kendi Wi-Fi ağı; odada gösterilir */
void game_set_wifi(const char* name, const char* password);
void game_set_note(const char* text);
/** Wi-Fi ekranı (yalnız oyun sürümü): ağ listesi ve şifre klavyesi */
enum { WIFI_ROWS = 5, WIFI_MAX = 20 };
enum { WIFI_NOTHING, WIFI_SCAN, WIFI_CONNECT, WIFI_SKIP, WIFI_FORGET, WIFI_FORGET_ALL }; // FORGET: ssid'in kaydını sil
typedef struct { char ssid[33]; int8_t rssi; bool locked; } WifiNet;
typedef struct { char ssid[33], password[65]; } WifiSaved;
typedef struct {
    WifiNet nets[WIFI_MAX]; int count, page, keys; // keys: 0 küçük, 1 büyük harf, 2 işaretler
    bool typing, busy, down, kept; // kept: şifre kayıttan geldi, ekranda yıldızlı
    int16_t x, y;
    char ssid[33], password[65]; const char* message;
    const WifiSaved* saved; int saved_count; // kayıtlı ağın şifresi hazır gelir, SİL kaydı siler
} WifiScreen;
/** Kayıtlı ad, bulunan ağın adı mı; "Ev" kaydı modemin "Ev_2.4GHz" ağını da tanır */
bool wifi_same(const char* saved, const char* found);
/** Dokunmayı işler, yapılacak işi döndürür (WIFI_...) */
int wifi_screen_touch(WifiScreen* screen, bool down, int x, int y);
void game_render_wifi(Game* game, uint16_t* out, int y0, int y1, const WifiScreen* screen);
/** Odada bağlanmayı beklerken kodun yerinin altında yazar; metin kalıcı olmalı */
void game_set_wifi_note(const char* text);
/** Odadaki WI-FI düğmesine basıldıysa bir kez true döner */
bool game_take_wifi(Game* game);
/** Kutu kendi ağını mı yayıyor (evdeki ağa bağlı değil) */
bool game_own_wifi(void);
extern const int CALIBRATION[3][2];
void game_render_calibration(Game* game, uint16_t* out, int y0, int y1, int step);
/** Menüdeki DOKUNMA düğmesine basıldıysa bir kez true döner */
bool game_take_calibrate(Game* game);
#endif

/** swapped: ekran, 16 bitlik rengin baytlarını ters sırada bekliyorsa true */
Game* game_create(const SaveData* save, uint32_t seed, bool swapped);
void game_destroy(Game* game);

/** Bir adım ilerletir. down: ekrana basılıyor mu, x/y: basılan yer */
void game_update(Game* game, float dt, bool down, int x, int y);

/** Karenin hazırlığı: ışınlar atılır, görünen nesneler sıralanır. Şeritlerden önce bir kez çağrılır. */
void game_prepare(Game* game);

/** Ekranın y0 (dahil) - y1 (hariç) satırlarını out dizisine çizer. RAM az olduğu için ekran şerit şerit çizilir. */
void game_render(Game* game, uint16_t* out, int y0, int y1);

bool game_wants_exit(const Game* game);
/** Kaydedilecek yeni bilgi varsa true döner ve save'i doldurur */
bool game_take_save(Game* game, SaveData* save);
void game_set_fine(int level); // görüntünün yumuşaklığı: 2 en iyi, 0 en hızlı (yalnız HD)
int game_fine(void);
void game_set_split(void (*split)(void (*job)(void*, int, int), void* data, int count));
void game_set_speed_note(const char* text); // duraklatınca FPS'in yanında görünür
void game_set_fps(Game* game, int fps);

// ---- Çok oyunculu: maçı kutu yönetir, tablet ve PC tarayıcıdan bağlanır ----
/** Kutu: oda açık mı (sunucu çalışmalı mı) */
bool game_is_host(const Game* game);
/** Kutu: odada görünen adres. Wi-Fi yoksa boş metin. */
void game_set_address(Game* game, const char* address);
/** Uzaktaki oyuncunun yazacağı kod; internet yokken boş */
void game_set_far_code(Game* game, const char* code);
/** Kutu: yeni oyuncu. Numarasını, yer yoksa -1 döner. */
int game_join(Game* game);
void game_leave(Game* game, int player);
/** Kutu: oyuncuya gönderilecek anlık durum. Uzunluğu döner. */
int game_snapshot(Game* game, int player, uint8_t* out);
/** Kutu: oyuncudan gelen hareket ve düğmeler */
void game_input(Game* game, int player, const uint8_t* data, int size);

/** Tarayıcı: oyunu bağlanan oyuncu olarak başlatır */
void game_start_client(Game* game);
void game_set_linked(Game* game, bool linked);
void game_apply(Game* game, const uint8_t* data, int size);
/** Tarayıcı: kutuya gönderilecek INPUT_SIZE bayt */
void game_message(Game* game, uint8_t* out);
bool game_is_playing(const Game* game);
/** İleri/geri ve yana yürüme, -1..1 */
void game_walk(Game* game, float forward, float side);
void game_turn(Game* game, float angle);
/** 0 roket, 1 uçak, 2 nükleer, 3 kay, 4 zıpla */
/** Ateş düğmesi basılı mı (klavye, fare veya tarayıcıdaki düğme) */
void game_fire(Game* game, bool on);
void game_button(Game* game, int button);

#ifdef __cplusplus
}
#endif
