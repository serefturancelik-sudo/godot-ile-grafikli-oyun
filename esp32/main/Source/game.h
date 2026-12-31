// Nükleer Savaşı Mini: oyunun çekirdeği. Tactility'yi tanımaz, bu yüzden bilgisayarda da test edilebilir.
#pragma once
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum { SCR_W = 320, SCR_H = 240 };
enum { ACH_COUNT = 10 };

/** SD karta yazılan kalıcı bilgiler */
typedef struct {
    int32_t achievements; // her başarım bir bit
    int32_t wins;
    int32_t best_kills;
    int32_t maps_won;     // her harita bir bit
} SaveData;

typedef struct Game Game;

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
void game_set_fps(Game* game, int fps);

#ifdef __cplusplus
}
#endif
