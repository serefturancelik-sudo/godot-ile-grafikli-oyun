// Aynı oyun çekirdeği (game.c) tarayıcı için WebAssembly'ye derlenir. sinf, cosf, atan2f JavaScript'ten gelir.
#ifdef HD
#define hd_alloc(size) ((void*)0) // resimler zaten bellekte
#endif
#include "../main/Source/game.c"

#define EXPORT(name) __attribute__((export_name(name)))
static _Alignas(8) uint8_t heap[sizeof(Game)];
static uint16_t screen[SCR_W * SCR_H];
static uint8_t buffer[SNAPSHOT_MAX];
static SaveData save;
static Game* game;

#ifdef HD_KUCUK
static _Alignas(8) uint8_t draw_heap[sizeof(HdState)], ray_heap[SCR_W * sizeof(Ray)];
void* calloc(size_t n, size_t size) { return n == SCR_W ? ray_heap : size == sizeof(HdState) ? draw_heap : heap; }
#else
void* calloc(size_t n, size_t size) { (void)n; (void)size; return heap; } // yalnız bir Game istenir
#endif
void free(void* p) { (void)p; }
void* memset(void* d, int v, size_t n) { for (volatile uint8_t* p = d; n--;) *p++ = (uint8_t)v; return d; }
void* memcpy(void* d, const void* s, size_t n) { volatile uint8_t* a = d; const uint8_t* b = s; while (n--) *a++ = *b++; return d; }

#ifdef HD
EXPORT("assets") void set_assets(const uint8_t* data) { game_set_assets(data); }
#endif
EXPORT("start") void start(int seed) { game = game_create(&save, (uint32_t)seed, false); game_start_client(game); }
EXPORT("screen") uint16_t* screen_address(void) { return screen; }
EXPORT("buffer") uint8_t* buffer_address(void) { return buffer; }
EXPORT("save") SaveData* save_address(void) { return &save; }
EXPORT("take_save") int take_save(void) { return game_take_save(game, &save); }
EXPORT("frame") void frame_step(float dt) { game_update(game, dt, false, 0, 0); game_prepare(game); game_render(game, screen, 0, SCR_H); }
EXPORT("apply") void apply(int size) { game_apply(game, buffer, size); }
EXPORT("message") void message(void) { game_message(game, buffer); }
EXPORT("linked") void linked(int on) { game_set_linked(game, on); }
EXPORT("playing") int playing(void) { return game_is_playing(game); }
EXPORT("walk") void walk(float forward, float side) { game_walk(game, forward, side); }
EXPORT("turn") void turn(float angle) { game_turn(game, angle); }
EXPORT("button") void press(int b) { game_button(game, b); }
EXPORT("fire") void fire(int on) { game_fire(game, on); }
