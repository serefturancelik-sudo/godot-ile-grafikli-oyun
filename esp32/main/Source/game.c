// Nükleer Savaşı Mini - oyun mantığı ve çizim
//
// Görüntü "ışın atma" (raycasting) ile çizilir: ekranın her sütunu için haritaya bir ışın atılır,
// duvara olan uzaklık sütunun boyunu verir. ESP32'de ekran kartı olmadığı için bu yöntem seçildi.
#include "game.h"
#if defined(HD) && !defined(HD_KUCUK) && !defined(__wasm__)
#define KUTU_WIFI // kutunun kendi Wi-Fi ekranı; tarayıcıdaki oyunda yoktur
#endif
#ifdef KUTU_WIFI
static bool wifi_asked; // odadaki WI-FI düğmesine basıldı
#endif
#include "font.h"
#include "maps.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

// Kod RAM'e yüklendiği için küçük derlenir (-Os); yalnız çizimin ağır yerleri hız için derlenir
#if defined(HD) && defined(ESP_PLATFORM)
#include <esp_attr.h>
#define HOT IRAM_ATTR __attribute__((optimize("O3", "fast-math"))) // çizim kodu RAM'den çalışır
#elif defined(__GNUC__) && !defined(__clang__)
#define HOT __attribute__((optimize("O2", "fast-math")))
#else
#define HOT
#endif

#define PI 3.14159265f
#define MAXF(a, b) ((a) > (b) ? (a) : (b))
#define MINF(a, b) ((a) < (b) ? (a) : (b))

enum { SOLDIERS = 8, TEAM = 4, MAX_FX = 12, SHADES = 16, TEX = 16, 
#ifdef HD
    MAX_VIS = 56 };
#else
    MAX_VIS = 24 };
#endif
enum { MATCH_TIME = 180, NUKE_TIME = 25, DOOR_TIME = 3 };
enum { PRICE_SMALL = 100, PRICE_AIR = 500, PRICE_NUKE = 2500 };

// ---- Renkler -------------------------------------------------------------------------------
enum {
    C_NONE, C_BLACK, C_WHITE, C_SKIN, C_TEAM, C_BLUE, C_RED, C_TEAM_D, C_BLUE_D, C_RED_D, C_GUN,
    C_BRICK, C_BRICK2, C_MORTAR, C_CONC, C_CONC2, C_YELLOW, C_CRATE, C_CRATE2, C_STEEL, C_STEEL2,
    C_WINDOW, C_GREEN, C_GREEN_D, C_ORANGE, C_FIRE, C_GREY, C_PANEL, C_FLOOR, C_FLOOR2, C_HILL, C_SKY, C_COUNT
};
static const uint32_t BASE_COLORS[C_COUNT] = {
    0, 0x0A0C10, 0xFFFFFF, 0xE0A878, 0, 0x2F7CF0, 0xE83A30, 0, 0x1A3F88, 0x8A1C18, 0x2A2E34,
    0xB05A32, 0xC87040, 0x8C8478, 0x969CA0, 0x70767C, 0xFFCC22, 0xB07C3C, 0x7A4F22, 0x2E7D9A, 0x1F566C,
    0x24384C, 0x5CEB48, 0x1F8030, 0xFF8A1C, 0xFFE070, 0x4A4F55, 0x18202C, 0x7D8A55, 0x66724A, 0x55684E, 0x7FC4F2 };

typedef struct { uint32_t wall, wall2, mortar, steel, steel2, floor, floor2, hill, sky, fog; } Theme;
static const Theme THEMES[MAP_COUNT + 1] = {
    { 0xB05A32, 0xC87040, 0x8C8478, 0x2E7D9A, 0x1F566C, 0x7D8A55, 0x66724A, 0x4F7050, 0x4FA8EE, 0xBFDDEE },
    { 0xD8B070, 0xC49A58, 0x9C7840, 0xA0522D, 0x7A3C20, 0xE0BC78, 0xCDA662, 0xC08A4A, 0x5FB4F0, 0xF2DDB0 },
    { 0xA8BCCB, 0x8FA6B8, 0xEAF4FA, 0xD0472E, 0x9A3220, 0xE6F0F6, 0xCFDEE8, 0x9DB8CC, 0x8FB8DA, 0xE4EEF5 },
    { 0x5A4A42, 0x4A3C36, 0x33302E, 0x5C4A40, 0x40342E, 0x5E5650, 0x4C4540, 0x3A2A24, 0x8C3A1C, 0xB0683A } }; // kül

// ---- Asker resmi (16x22). H kask, S ten, T takım, t koyu takım, G silah, B bot -------------
static const char* const SPR_STAND[22] = {
    ".....HHHHHH.....", "....HHHHHHHH....", "....HHHHHHHH....", "....HSSSSSSH....", "....SKSSSKSS....", ".....SSSSSS.....",
    "......SSSS......", "...TTTTTTTTTT...", "..TTTTTTTTTTTT..", "..TTtTTTTTTtTT..", "..TTtTTGGTTtTT..", "..SSGGGGGGGGSS..",
    "...SGGGGGGGGS...", "....tTTGGTTt....", "....tttttttt....", "....tttttttt....", "....ttt..ttt....", "....ttt..ttt....",
    "....ttt..ttt....", "....ttt..ttt....", "...BBBB..BBBB...", "...BBBB..BBBB..." };
static const char* const LEGS_WALK[6] = {
    "...tttt..ttt....", "...ttt....ttt...", "..ttt.....BBBB..", "..ttt.....BBBB..", ".BBBB...........", ".BBBB..........." };

typedef struct { int16_t top, bottom; int16_t door_bottom; uint8_t tex, u, shade, door_shade; float dist, door_dist; } Column;
typedef struct {
    float x, y, angle, fire_cd, respawn, think, slide, strafe, walk, muzzle;
    float jump, z; // zıplama: kalan süre ve ayağın yerden yüksekliği
    int8_t hp, target, last_hit_by;
    bool alive, moving, in_bunker;
} Soldier;
enum { FX_NONE, FX_BOOM, FX_ROCKET, FX_PLANE_BOMB, FX_RADIATION, FX_SPARK, FX_MUSHROOM, FX_CORPSE };
typedef struct { uint8_t kind, owner; float x, y, z, vx, vy, t, life; } Fx;
typedef struct { float dist; int16_t cx, top, w, h; uint8_t kind, id, shade; } Vis;
enum { ST_MENU, ST_ACH, ST_PLAY, ST_PAUSE, ST_END, ST_LOBBY };
enum { NET_SOLO, NET_HOST, NET_CLIENT };
// Bir oyuncunun başına gelenler. Kutudaki oyuncuda hemen işlenir, uzaktakine ağdan gönderilir.
enum { EV_KILL, EV_BOMB, EV_AIR, EV_STREAK, EV_DEATH, EV_HURT, EV_SIREN, EV_SHELTER, EV_FLASH };
typedef struct { int money, kills, streak; uint16_t events; uint8_t spawn_seq;  float fire_t; } Player;
enum { A_FIRST, A_STREAK, A_BOMB, A_AIR, A_NUKE, A_SHELTER, A_DOOR, A_WIN, A_HARD, A_MAPS };
static const char* const ACH_NAME[ACH_COUNT] = { "İLK KAN", "5'Lİ SERİ", "BOMBACI", "HAVA DESTEĞİ", "NÜKLEER GÜÇ",
    "SIĞINAKTA", "SON SANİYE", "ZAFER", "ZOR ZAFER", "GEZGİN" };
static const char* const ACH_INFO[ACH_COUNT] = { "BİR DÜŞMAN ELE", "ÖLMEDEN 5 ELEME", "ROKETLE ELE", "UÇAK BOMBASIYLA ELE",
    "BÜYÜK BOMBAYI AT", "NÜKLEERDEN KURTUL", "KAPANAN KAPIDAN KAY", "BİR MAÇ KAZAN", "ZOR MODDA KAZAN", "3 HARİTADA KAZAN" };
static const char* const MAP_NAME[MAP_COUNT] = { "YIKIK KASABA", "ÇÖL KARAKOLU", "KAR LİMANI" };
static const char* const LEVEL_NAME[3] = { "KOLAY", "NORMAL", "ZOR" };

struct Game {
    uint16_t pal[C_COUNT * 2][SHADES]; // ikinci yarı: duvarların gölgeli yüzü
#ifndef HD
    uint8_t tex[6][TEX * TEX];
    Column col[SCR_W];
#endif
    char map[MAP_N][MAP_N];
    uint8_t field[3][MAP_N * MAP_N]; // 0: maviye, 1: kırmızıya, 2: sığınağa uzaklık
    uint16_t queue[MAP_N * MAP_N];
    Soldier s[SOLDIERS];
    Fx fx[MAX_FX];
    Vis vis[MAX_VIS];
    int vis_count;
    uint32_t rng;
    bool swapped, ash, exit, save_dirty, show_new_best;
    SaveData save;
    int state, map_id, level, score[2], fps;
    // çok oyunculu
    int net, me; bool joined[MAX_REMOTE], versus, linked; uint8_t humans; // humans: tarayıcıda, gerçek oyuncuların askerleri (bit)
   
    Player p[SOLDIERS];
    float net_x[SOLDIERS], net_y[SOLDIERS], net_a[SOLDIERS];
    float key_f, key_s, look_t; bool key_fire, fire_sent; uint8_t buttons; char address[28], far_code[8];
    float time, field_t, flash, shake, hurt, eye, horizon_shift, menu_angle;
    // nükleer bomba
    float nuke; int nuke_owner; float door, door_reopen; bool red_nuke_done, door_slid;
    // dokunma
    bool was_down; int touch_kind, tx, ty, last_x; float stick_x, stick_y, coast;
    char msg[40]; float msg_t; uint8_t msg_color;
    int toast; float toast_t; uint16_t toast_queue;
    int horizon; float cam_x, cam_y, cam_a, cam_cos, cam_sin;
    float slide_dx, slide_dy;
};

// ---- Küçük yardımcılar ---------------------------------------------------------------------
static float rnd(Game* g) { // 0..1
    g->rng ^= g->rng << 13; g->rng ^= g->rng >> 17; g->rng ^= g->rng << 5;
    return (float)(g->rng & 0xFFFFFF) / 16777216.0f;
}
static float clampf(float v, float a, float b) { return v < a ? a : v > b ? b : v; }
static float wrap(float a) { while (a > PI) a -= 2 * PI; while (a < -PI) a += 2 * PI; return a; }
static float dist2d(float x, float y) { return sqrtf(x * x + y * y); }
static int team_of(int i) { return i < TEAM ? 0 : 1; }
/** Uzaktaki oyuncunun yönettiği asker */
static int soldier_of(const Game* g, int player) {
    static const uint8_t SAME[MAX_REMOTE] = { 1, 2, 3 }, VERSUS[MAX_REMOTE] = { 4, 1, 5 };
    return g->versus ? VERSUS[player] : SAME[player];
}
static bool is_human(const Game* g, int i) {
    if (i == g->me || g->humans >> i & 1) return true;
    if (g->net == NET_HOST) for (int k = 0; k < MAX_REMOTE; k++) if (g->joined[k] && soldier_of(g, k) == i) return true;
    return false;
}
static char* put_str(char* p, const char* s) { while (*s) *p++ = *s++; *p = 0; return p; }
static char* put_int(char* p, int v) {
    char t[12]; int n = 0;
    if (v < 0) { *p++ = '-'; v = -v; }
    do { t[n++] = (char)('0' + v % 10); v /= 10; } while (v);
    while (n) *p++ = t[--n];
    *p = 0; return p;
}
static void say(Game* g, const char* text, int color) { put_str(g->msg, text); g->msg_t = 2.2f; g->msg_color = (uint8_t)color; }

static uint16_t pack(const Game* g, int r, int gr, int b) {
    uint16_t c = (uint16_t)(((r >> 3) << 11) | ((gr >> 2) << 5) | (b >> 3));
    return g->swapped ? (uint16_t)((c << 8) | (c >> 8)) : c;
}

// Her rengin sise doğru 16 tonunu önceden hesaplar; çizerken çarpma yapılmaz
static void build_palette(Game* g) {
    const Theme* t = &THEMES[g->ash ? MAP_COUNT : g->map_id];
    for (int i = 0; i < C_COUNT * 2; i++) {
        int id = i % C_COUNT;
        uint32_t c = BASE_COLORS[id];
        switch (id) {
            case C_BRICK: c = t->wall; break; case C_BRICK2: c = t->wall2; break; case C_MORTAR: c = t->mortar; break;
            case C_STEEL: c = t->steel; break; case C_STEEL2: c = t->steel2; break;
            case C_FLOOR: c = t->floor; break; case C_FLOOR2: c = t->floor2; break;
            case C_HILL: c = t->hill; break; case C_SKY: c = t->sky; break; default: break;
        }
        int dark = i >= C_COUNT ? 70 : 100;
        for (int s = 0; s < SHADES; s++) {
            int f = s * 100 / (SHADES + 3), k = 100 - f;
            int r = (int)(((c >> 16) & 255) * dark / 100 * k + ((t->fog >> 16) & 255) * f) / 100;
            int gr = (int)(((c >> 8) & 255) * dark / 100 * k + ((t->fog >> 8) & 255) * f) / 100;
            int b = (int)((c & 255) * dark / 100 * k + (t->fog & 255) * f) / 100;
            g->pal[i][s] = pack(g, r, gr, b);
        }
    }
}

enum { T_WALL, T_WINDOW, T_CRATE, T_STEEL, T_BUNKER, T_DOOR };
#ifndef HD
static void build_textures(Game* g) {
    for (int y = 0; y < TEX; y++) for (int x = 0; x < TEX; x++) {
        int row = y / 4, bx = (x + (row & 1) * 4) & 7;
        uint8_t brick = (y % 4 == 3 || bx == 7) ? C_MORTAR : ((bx * 7 + row * 5) % 5 < 2 ? C_BRICK2 : C_BRICK);
        g->tex[T_WALL][y * TEX + x] = brick;
        bool frame = x >= 3 && x <= 12 && y >= 3 && y <= 10, glass = x >= 4 && x <= 11 && y >= 4 && y <= 9;
        g->tex[T_WINDOW][y * TEX + x] = glass ? ((x == 7 || y == 6) ? C_MORTAR : (x + y) % 9 == 0 ? C_WHITE : C_WINDOW) : frame ? C_MORTAR : brick;
        bool edge = x < 2 || x > 13 || y < 2 || y > 13;
        g->tex[T_CRATE][y * TEX + x] = edge ? C_CRATE2 : (x == y || x == y + 1 || x + y == 15 || x + y == 16) ? C_CRATE2 : C_CRATE;
        g->tex[T_STEEL][y * TEX + x] = (y == 0 || y == 15) ? C_GREY : (x % 4 == 3) ? C_STEEL2 : C_STEEL;
        g->tex[T_BUNKER][y * TEX + x] = (y >= 2 && y <= 4) ? (((x + y) / 3) & 1 ? C_BLACK : C_YELLOW) : (y == 9 || (x == 7 && y > 9)) ? C_CONC2 : C_CONC;
        g->tex[T_DOOR][y * TEX + x] = y >= 13 ? (((x + y) / 3) & 1 ? C_BLACK : C_YELLOW) : (y % 3 == 2) ? C_GREY : C_CONC2;
    }
}
#endif
#ifndef HD
static int tex_of(char c) {
    switch (c) { case 'W': return T_WINDOW; case 'C': return T_CRATE; case 'K': return T_STEEL; case 'B': return T_BUNKER; default: return T_WALL; }
}
#endif
static char cell(const Game* g, int x, int y) { return (x < 0 || y < 0 || x >= MAP_N || y >= MAP_N) ? '#' : g->map[y][x]; }
static bool solid(char c) { return c == '#' || c == 'W' || c == 'C' || c == 'K' || c == 'B'; }

static void award(Game* g, int id) {
    if (g->save.achievements & (1 << id)) return;
    g->save.achievements |= 1 << id;
    g->toast_queue |= (uint16_t)(1 << id);
    if (g->net == NET_CLIENT) g->buttons |= 1 << (id == A_DOOR ? 5 : 4); // parayı kutu verir
    else g->p[g->me].money += id == A_DOOR ? 2000 : 300;
    g->save_dirty = true;
}

static void local_event(Game* g, int ev) {
    switch (ev) {
        case EV_KILL: say(g, "ELEDİN! +100$", C_YELLOW); award(g, A_FIRST); break;
        case EV_BOMB: award(g, A_BOMB); break;
        case EV_AIR: award(g, A_AIR); break;
        case EV_STREAK: award(g, A_STREAK); break;
        case EV_DEATH: say(g, "ELENDİN!", C_RED); break;
        case EV_HURT: g->hurt = 0.5f; break;
        case EV_SIREN: say(g, "SIĞINAĞA KOŞ!", C_ORANGE); break;
        case EV_SHELTER: award(g, A_SHELTER); say(g, "KURTULDUN!", C_GREEN); break;
        case EV_FLASH: g->flash = 1.6f; g->shake = 1.5f; break;
        default: break;
    }
}
static void notify(Game* g, int i, int ev) {
    if (i == g->me) local_event(g, ev);
    else if (is_human(g, i)) g->p[i].events |= (uint16_t)(1 << ev);
}

static Fx* add_fx(Game* g, int kind, int owner, float x, float y, float life) {
    Fx* best = &g->fx[0];
    for (int i = 0; i < MAX_FX; i++) {
        if (g->fx[i].kind == FX_NONE) { best = &g->fx[i]; break; }
        // Yer yoksa en önemsizi (kıvılcım, ceset) silinir
        if (g->fx[i].kind == FX_CORPSE || g->fx[i].kind == FX_SPARK) best = &g->fx[i];
    }
    memset(best, 0, sizeof(*best));
    best->kind = (uint8_t)kind; best->owner = (uint8_t)owner; best->x = x; best->y = y; best->life = life; best->z = 0.5f;
    return best;
}

/** İki nokta arasında duvar var mı */
static bool sees(const Game* g, float x0, float y0, float x1, float y1) {
    float dx = x1 - x0, dy = y1 - y0;
    int n = (int)(MAXF(fabsf(dx), fabsf(dy)) * 5) + 1;
    dx /= n; dy /= n;
    for (int i = 0; i < n; i++) {
        x0 += dx; y0 += dy;
        char c = cell(g, (int)x0, (int)y0);
        if (solid(c) || (c == 'D' && g->door < 0.45f)) return false;
    }
    return true;
}

/** Verilen karelerden yayılarak her karenin uzaklığını bulur (BFS). Botlar azalan sayıyı izler. */
static void flood(Game* g, int id) {
    uint8_t* f = g->field[id];
    memset(f, 255, MAP_N * MAP_N);
    int head = 0, tail = 0;
    if (id == 2) {
        for (int i = 0; i < MAP_N * MAP_N; i++) if (g->map[i / MAP_N][i % MAP_N] == 'b') { f[i] = 0; g->queue[tail++] = (uint16_t)i; }
    } else {
        for (int i = 0; i < SOLDIERS; i++) if (team_of(i) == id && g->s[i].alive) {
            int k = (int)g->s[i].y * MAP_N + (int)g->s[i].x;
            if (f[k]) { f[k] = 0; g->queue[tail++] = (uint16_t)k; }
        }
    }
    while (head < tail) {
        int k = g->queue[head++], x = k % MAP_N, y = k / MAP_N;
        for (int d = 0; d < 4; d++) {
            int nx = x + (d == 0) - (d == 1), ny = y + (d == 2) - (d == 3);
            if (solid(cell(g, nx, ny))) continue;
            int nk = ny * MAP_N + nx;
            if (f[nk] == 255) { f[nk] = (uint8_t)MINF(254, f[k] + 1); g->queue[tail++] = (uint16_t)nk; }
        }
    }
}

static void spawn(Game* g, int i) {
    Soldier* s = &g->s[i];
    char want = team_of(i) ? '2' : '1';
    int skip = i % TEAM;
    for (int y = 0; y < MAP_N; y++) for (int x = 0; x < MAP_N; x++) if (g->map[y][x] == want && skip-- == 0) { s->x = x + 0.5f; s->y = y + 0.5f; }
    s->hp = 100; s->alive = true; s->slide = 0; s->jump = s->z = 0; s->target = -1; s->last_hit_by = -1; s->fire_cd = 0.8f;
    s->angle = team_of(i) ? -PI * 0.75f : PI * 0.25f;
    g->p[i].spawn_seq++;
    if (i == g->me) { g->eye = 0.5f; g->hurt = 0; }
}

static void start_match(Game* g) {
    for (int y = 0; y < MAP_N; y++) memcpy(g->map[y], MAPS[g->map_id][y], MAP_N);
    memset(g->s, 0, sizeof(g->s)); memset(g->fx, 0, sizeof(g->fx));
    g->ash = false; build_palette(g);
    for (int i = 0; i < SOLDIERS; i++) { spawn(g, i); g->p[i].money = 300; g->p[i].kills = g->p[i].streak = 0; g->p[i].events = 0; }
    g->score[0] = g->score[1] = 0;
    g->time = MATCH_TIME; g->field_t = 0; g->nuke = 0; g->door = 1; g->door_reopen = 0; g->red_nuke_done = false; g->door_slid = false;
    g->flash = g->shake = g->hurt = 0; g->msg_t = 0; g->show_new_best = false;
    for (int i = 0; i < 3; i++) flood(g, i);
}

static void kill(Game* g, int victim, int killer, int weapon) {
    Soldier* v = &g->s[victim];
    if (!v->alive) return;
    v->alive = false; v->respawn = 3; v->hp = 0;
    add_fx(g, FX_CORPSE, victim, v->x, v->y, 6);
    if (team_of(killer) != team_of(victim)) {
        g->score[team_of(killer)]++;
        if (is_human(g, killer)) {
            Player* k = &g->p[killer];
            k->kills++; k->streak++; k->money += 100;
            notify(g, killer, EV_KILL);
            if (k->streak >= 5) notify(g, killer, EV_STREAK);
            if (weapon == 1) notify(g, killer, EV_BOMB);
            if (weapon == 2) notify(g, killer, EV_AIR);
        }
    }
    g->p[victim].streak = 0;
    notify(g, victim, EV_DEATH);
}
static void damage(Game* g, int victim, int by, int amount, int weapon) {
    Soldier* v = &g->s[victim];
    if (!v->alive || (team_of(by) == team_of(victim))) return;
    v->last_hit_by = (int8_t)by;
    if (is_human(g, victim)) { notify(g, victim, EV_HURT); if (g->level == 0) amount = amount * 6 / 10; }
    if (v->hp <= amount) kill(g, victim, by, weapon); else v->hp = (int8_t)(v->hp - amount);
}

static void shake_from(Game* g, float x, float y) {
    float d = dist2d(g->s[g->me].x - x, g->s[g->me].y - y);
    g->shake = MAXF(g->shake, clampf(1.2f - d / 10, 0, 1));
}

static void explode(Game* g, float x, float y, float radius, int by, int weapon) {
    Fx* f = add_fx(g, FX_BOOM, by, x, y, weapon == 2 ? 0.9f : 0.6f);
    f->vx = radius;
    for (int i = 0; i < SOLDIERS; i++) {
        float d = dist2d(g->s[i].x - x, g->s[i].y - y);
        if (d < radius && sees(g, x, y, g->s[i].x, g->s[i].y)) damage(g, i, by, (int)(130 * (1 - d / radius * 0.6f)), weapon);
    }
    int r = (int)radius;
    for (int cy = (int)y - r; cy <= (int)y + r; cy++) for (int cx = (int)x - r; cx <= (int)x + r; cx++)
        if (cell(g, cx, cy) == 'C') g->map[cy][cx] = '.'; // sandık parçalanır
    shake_from(g, x, y);
}

static bool can_stand(const Game* g, float x, float y, bool sliding) {
    const float r = 0.22f;
    for (int i = 0; i < 4; i++) {
        char c = cell(g, (int)(x + (i & 1 ? r : -r)), (int)(y + (i & 2 ? r : -r)));
        if (solid(c)) return false;
        if (c == 'D' && g->door < (sliding ? 0.12f : 0.55f)) return false; // yarı kapalı kapıdan yalnız kayarak geçilir
    }
    return true;
}
static void move(Game* g, Soldier* s, float dx, float dy) {
    bool slide = s->slide > 0;
    if (can_stand(g, s->x + dx, s->y, slide)) s->x += dx;
    if (can_stand(g, s->x, s->y + dy, slide)) s->y += dy;
    s->in_bunker = cell(g, (int)s->x, (int)s->y) == 'b';
}

static void shoot_at(Game* g, int from, int to, float chance, int dmg) {
    Soldier *a = &g->s[from], *b = &g->s[to];
    a->muzzle = 0.08f;
    if (rnd(g) < chance) {
        damage(g, to, from, dmg, 0);
        if (to != 0) add_fx(g, FX_SPARK, 0, b->x, b->y, 0.15f)->z = 0.35f + rnd(g) * 0.3f;
    }
}
static void fire_rocket(Game* g, int from) {
    Soldier* s = &g->s[from];
    Fx* f = add_fx(g, FX_ROCKET, from, s->x + cosf(s->angle) * 0.4f, s->y + sinf(s->angle) * 0.4f, 3);
    f->vx = cosf(s->angle) * 9; f->vy = sinf(s->angle) * 9; f->z = 0.45f;
}
static void launch_nuke(Game* g, int by) {
    g->nuke = NUKE_TIME; g->nuke_owner = by; g->door = 1; g->door_reopen = 0; g->door_slid = false;
    for (int i = 0; i < SOLDIERS; i++) notify(g, i, EV_SIREN);
}

/** En yakın görünen düşman, yoksa -1 */
static int visible_enemy(const Game* g, int i, float range) {
    int best = -1; const Soldier* s = &g->s[i];
    for (int j = 0; j < SOLDIERS; j++) {
        if (team_of(j) == team_of(i) || !g->s[j].alive) continue;
        float d = dist2d(g->s[j].x - s->x, g->s[j].y - s->y);
        if (d < range && sees(g, s->x, s->y, g->s[j].x, g->s[j].y)) { range = d; best = j; }
    }
    return best;
}

static void update_bot(Game* g, int i, float dt) {
    Soldier* s = &g->s[i];
    static const float SPEED[3] = { 1.5f, 1.9f, 2.3f }, HIT[3] = { 0.20f, 0.32f, 0.40f }, WAIT[3] = { 1.1f, 0.75f, 0.6f };
    int lv = team_of(i) ? g->level : 1; // zorluk yalnız düşmanı etkiler
    bool hide = g->nuke > 0 && g->nuke < 19 - (i % TEAM) * 2;
    if ((s->think -= dt) <= 0) {
        s->think = 0.2f + rnd(g) * 0.15f;
        s->target = (int8_t)visible_enemy(g, i, 9);
        if (rnd(g) < 0.3f) s->strafe = rnd(g) * 2 - 1;
    }
    float speed = SPEED[lv] * (hide ? 1.35f : 1), dx = 0, dy = 0;
    bool fight = s->target >= 0 && g->s[s->target].alive;
    float dist = 0;
    if (fight) {
        Soldier* t = &g->s[s->target];
        dist = dist2d(t->x - s->x, t->y - s->y);
        s->angle = atan2f(t->y - s->y, t->x - s->x);
        if ((s->fire_cd -= dt) <= 0) {
            s->fire_cd = WAIT[lv] * (0.7f + rnd(g) * 0.6f);
            if (lv == 2 && team_of(i) && dist > 3.5f && rnd(g) < 0.12f) fire_rocket(g, i);
            else shoot_at(g, i, s->target, HIT[lv] * clampf(1.25f - dist / 12, 0.3f, 1) * (g->s[s->target].slide > 0 ? 0.4f : g->s[s->target].z > 0.1f ? 0.6f : 1), 9 + (int)(rnd(g) * 7));
        }
    }
    s->moving = false;
    if (hide && s->in_bunker) return;
    if (fight && !hide && dist < 6) { // çatışırken yana kaçar
        dx = -sinf(s->angle) * s->strafe * speed * 0.6f; dy = cosf(s->angle) * s->strafe * speed * 0.6f;
    } else {
        const uint8_t* f = g->field[hide ? 2 : !team_of(i)];
        int x = (int)s->x, y = (int)s->y, bx = x, by = y, best = f[y * MAP_N + x];
        for (int d = 0; d < 4; d++) {
            int k = (d + i) & 3, nx = x + (k == 0) - (k == 1), ny = y + (k == 2) - (k == 3);
            if (!solid(cell(g, nx, ny)) && f[ny * MAP_N + nx] < best) { best = f[ny * MAP_N + nx]; bx = nx; by = ny; }
        }
        // Kare ortasından biraz sapma: botlar üst üste yürümesin
        float gx = bx + 0.5f + ((i & 1) ? 0.12f : -0.12f) - s->x, gy = by + 0.5f + ((i & 2) ? 0.12f : -0.12f) - s->y, l = dist2d(gx, gy);
        if (l > 0.05f) { dx = gx / l * speed; dy = gy / l * speed; if (!fight) s->angle += wrap(atan2f(dy, dx) - s->angle) * MINF(1, dt * 8); }
    }
    if (hide && g->door < 0.7f && s->slide <= 0) s->slide = 0.6f; // kapı kapanırken o da kayar
    if (dx != 0 || dy != 0) { s->moving = true; s->walk += dt * 6; move(g, s, dx * dt, dy * dt); }
}

static void detonate(Game* g) {
    g->nuke = 0; g->door = 0; g->door_reopen = 3;
    // Kapının tam altında kalan içeri alınır
    for (int i = 0; i < SOLDIERS; i++) {
        Soldier* s = &g->s[i];
        if (s->alive && cell(g, (int)s->x, (int)s->y) == 'D') { s->x = (int)s->x + (cell(g, (int)s->x + 1, (int)s->y) == 'b' ? 1.5f : -0.5f); s->in_bunker = true; g->p[i].spawn_seq++; }
    }
    for (int i = 0; i < SOLDIERS; i++) {
        notify(g, i, EV_FLASH);
        if (!g->s[i].alive) continue;
        if (g->s[i].in_bunker) notify(g, i, EV_SHELTER); else kill(g, i, g->nuke_owner, 3);
    }
    for (int y = 0; y < MAP_N; y++) for (int x = 0; x < MAP_N; x++) if (g->map[y][x] == 'C') g->map[y][x] = '.';
    g->ash = true; build_palette(g);
    add_fx(g, FX_MUSHROOM, 0, 12, 12, 7);
}

static void update_fx(Game* g, float dt) {
    for (int i = 0; i < MAX_FX; i++) {
        Fx* f = &g->fx[i];
        if (f->kind == FX_NONE) continue;
        f->t += dt;
        if (f->kind == FX_ROCKET) {
            bool hit = false;
            for (int k = 0; k < 3 && !hit; k++) {
                f->x += f->vx * dt / 3; f->y += f->vy * dt / 3;
                char c = cell(g, (int)f->x, (int)f->y);
                hit = solid(c) || (c == 'D' && g->door < 0.5f);
                for (int j = 0; j < SOLDIERS; j++) if (g->s[j].alive && team_of(j) != team_of(f->owner) && dist2d(g->s[j].x - f->x, g->s[j].y - f->y) < 0.4f) hit = true;
            }
            if (hit) {
                float x = f->x - f->vx * 0.012f, y = f->y - f->vy * 0.012f; int by = f->owner;
                f->kind = FX_NONE; explode(g, x, y, 1.9f, by, 1); continue;
            }
        } else if (f->kind == FX_PLANE_BOMB) {
            f->z = 2.6f * (1 - f->t / f->life) + 0.1f;
            if (f->t >= f->life) {
                float x = f->x, y = f->y; int by = f->owner;
                f->kind = FX_NONE; explode(g, x, y, 3.2f, by, 2);
                add_fx(g, FX_RADIATION, by, x, y, 8); continue;
            }
        } else if (f->kind == FX_RADIATION) {
            int tick = (int)(f->t * 2), old = (int)((f->t - dt) * 2);
            if (tick != old) for (int j = 0; j < SOLDIERS; j++) if (dist2d(g->s[j].x - f->x, g->s[j].y - f->y) < 1.8f) damage(g, j, f->owner, 12, 2);
        }
        if (f->t >= f->life) f->kind = FX_NONE;
    }
}

// ---- Dokunma ve oyuncu ---------------------------------------------------------------------
enum { TK_NONE, TK_STICK, TK_LOOK, TK_BUTTON, TK_FIRE };
enum { STICK_X = 58, STICK_Y = 180, STICK_R = 46, BTN_X = 262, BTN_W = 56, BTN_H = 41, BTN_Y = 58, BTN_STEP = 45 };

enum { JUMP_X = 204, JUMP_Y = 193 }; // ZIPLA, KAY düğmesinin solunda
#ifdef HD // web'deki gibi yuvarlak düğmeler: 0 roket, 1 uçak, 2 nükleer, 3 kay, 4 zıpla, 5 ateş. Parmak için biraz daha büyük
static const struct { int16_t x, y, r; } SPOT[6] = { { 294, 56, 20 }, { 294, 100, 20 }, { 294, 144, 20 }, { 291, 207, 27 }, { 236, 213, 23 }, { 238, 159, 28 } };
static int spot_at(int x, int y) {
    int best = -1, near = 1 << 20;
    for (int i = 0; i < 6; i++) { const int dx = x - SPOT[i].x, dy = y - SPOT[i].y, r = SPOT[i].r + 5, d = dx * dx + dy * dy; if (d <= r * r && d - r * r < near) { best = i; near = d - r * r; } }
    return best;
}
#endif
enum { FIRE_X = 190, FIRE_Y = 128, FIRE_W = 64, FIRE_H = 58 }; // ATEŞ: basılı tutup kaydırınca asker döner
#define FIRE_HOLD 0.2f // kısa dokunuş da bir mermi atar
#define JUMP_TIME 0.62f
#define JUMP_HEIGHT 0.42f
static const int PRICE[3] = { PRICE_SMALL, PRICE_AIR, PRICE_NUKE };

/** Bomba atar. Kutuda çalışır; uzaktaki oyuncunun düğmesi de buraya gelir. */
static void use_weapon(Game* g, int i, int b) {
    Soldier* p = &g->s[i];
    if (!p->alive || g->p[i].money < PRICE[b] || (b == 2 && (g->nuke > 0 || g->door_reopen > 0))) return;
    g->p[i].money -= PRICE[b];
    if (b == 0) { fire_rocket(g, i); p->muzzle = 0.15f; }
    else if (b == 1) { // bakılan yöne, ilk engelin önüne düşer
        float x = p->x, y = p->y, dx = cosf(p->angle) * 0.2f, dy = sinf(p->angle) * 0.2f;
        for (int k = 0; k < 45; k++) {
            char c = cell(g, (int)(x + dx), (int)(y + dy));
            if (solid(c) || c == 'D') break;
            x += dx; y += dy;
        }
        int e = visible_enemy(g, i, 10);
        if (e >= 0 && fabsf(wrap(atan2f(g->s[e].y - p->y, g->s[e].x - p->x) - p->angle)) < 0.45f) { x = g->s[e].x; y = g->s[e].y; }
        add_fx(g, FX_PLANE_BOMB, i, x, y, 1.6f);
    } else launch_nuke(g, i);
}

/** Bu ekrandaki oyuncu bir düğmeye bastı: 0 roket, 1 uçak, 2 nükleer, 3 kay, 4 zıpla */
static void press_button(Game* g, int b) {
    Soldier* p = &g->s[g->me];
    if (!p->alive || g->state != ST_PLAY) return;
    if (b == 3) {
        if (p->slide > 0 || p->jump > 0) return;
        p->slide = 0.65f;
        g->slide_dx = cosf(p->angle); g->slide_dy = sinf(p->angle);
        return;
    }
    if (b == 4) { if (p->slide <= 0 && p->jump <= 0) p->jump = JUMP_TIME; return; }
    if (b == 2 && (g->nuke > 0 || g->door_reopen > 0)) { say(g, "BOMBA ZATEN YOLDA", C_WHITE); return; }
    if (g->p[g->me].money < PRICE[b]) { say(g, "PARAN YETMİYOR", C_RED); return; }
    if (g->net == NET_CLIENT) g->buttons |= 1 << b; else use_weapon(g, g->me, b);
    if (b == 1) say(g, "UÇAK GELİYOR!", C_YELLOW);
    if (b == 2) { say(g, "BÜYÜK BOMBA YOLDA!", C_ORANGE); award(g, A_NUKE); }
}

void game_turn(Game* g, float angle) { g->s[g->me].angle = wrap(g->s[g->me].angle + angle); if (angle != 0) g->look_t = 0.25f; }

static void update_touch(Game* g, float dt, bool down, int x, int y) {
    bool begin = down && !g->was_down;
    if (begin) {
        g->last_x = x;
#ifdef HD
        const int spot = spot_at(x, y);
        if (spot == 5) g->touch_kind = TK_FIRE;
        else if (spot >= 0) { g->touch_kind = TK_BUTTON; press_button(g, spot); }
        else if (x > 280 && y < 30) { g->touch_kind = TK_BUTTON; g->state = ST_PAUSE; }
#else
        if (x >= JUMP_X && x < BTN_X - 4 && y >= JUMP_Y) { g->touch_kind = TK_BUTTON; press_button(g, 4); }
        else if (x >= BTN_X - 4 && y >= BTN_Y - 3) { g->touch_kind = TK_BUTTON; press_button(g, MINF(3, (y - BTN_Y + 3) / BTN_STEP)); }
        else if (x > 280 && y < 30) { g->touch_kind = TK_BUTTON; g->state = ST_PAUSE; }
        else if (x >= FIRE_X && x < FIRE_X + FIRE_W && y >= FIRE_Y && y < FIRE_Y + FIRE_H) g->touch_kind = TK_FIRE;
#endif
        else if (x < 128 && y > 108) g->touch_kind = TK_STICK;
        else g->touch_kind = TK_LOOK;
    }
    if (!down) g->touch_kind = TK_NONE;
    if (g->touch_kind == TK_STICK) {
        float sx = clampf((x - STICK_X) / (float)STICK_R, -1, 1), sy = clampf((y - STICK_Y) / (float)STICK_R, -1, 1);
        // Direnç tipi ekran titrer, değerler yumuşatılır
        float k = MINF(1, dt * 14);
        g->stick_x += (sx - g->stick_x) * k; g->stick_y += (sy - g->stick_y) * k;
        g->coast = 0.45f;
    } else {
        // Ekran tek parmak algılar: düğmeye basmak için çubuk bırakılınca asker az daha koşar
        g->stick_x = 0;
        if ((g->coast -= dt) <= 0 || (g->touch_kind != TK_BUTTON && g->touch_kind != TK_FIRE)) g->stick_y *= MAXF(0, 1 - dt * (g->coast > 0 ? 3 : 14));
    }
    if (g->touch_kind == TK_FIRE || g->key_fire) g->p[g->me].fire_t = FIRE_HOLD;
    if (g->touch_kind == TK_LOOK || g->touch_kind == TK_FIRE) {
        int dx = x - g->last_x;
        if (dx > -60 && dx < 60) game_turn(g, dx * 0.011f);
        g->last_x = x;
    }
}

/** Oyuncu ateş ederken: nişangâha en yakın düşmanı vurur, yoksa mermi duvara gider */
static void human_fire(Game* g, int i, float dt) {
    Soldier* p = &g->s[i]; Player* o = &g->p[i];
    p->fire_cd = MAXF(0, p->fire_cd - dt); o->fire_t -= dt;
    if (!p->alive || o->fire_t <= 0 || p->fire_cd > 0) return;
    p->fire_cd = 0.17f;
    int best = -1; float least = 1;
    for (int j = 0; j < SOLDIERS; j++) {
        const Soldier* e = &g->s[j]; float dx = e->x - p->x, dy = e->y - p->y, d = dist2d(dx, dy);
        if (team_of(j) == team_of(i) || !e->alive || d > 11) continue;
        float off = fabsf(wrap(atan2f(dy, dx) - p->angle)) / (0.05f + 0.28f / MAXF(0.3f, d)); // 1: askerin kenarı
        if (off < least && sees(g, p->x, p->y, e->x, e->y)) { least = off; best = j; }
    }
    if (best >= 0) { shoot_at(g, i, best, 0.85f, 14); return; }
    p->muzzle = 0.08f;
    float x = p->x, y = p->y, dx = cosf(p->angle) * 0.2f, dy = sinf(p->angle) * 0.2f;
    for (int k = 0; k < 55; k++) {
        char c = cell(g, (int)(x + dx), (int)(y + dy));
        if (solid(c) || (c == 'D' && g->door < 0.45f)) { add_fx(g, FX_SPARK, 0, x, y, 0.15f)->z = 0.45f; break; }
        x += dx; y += dy;
    }
}

/** Bu ekrandaki oyuncunun yürümesi, dönmesi, kayması */
static void control_player(Game* g, float dt) {
    Soldier* p = &g->s[g->me];
    if (!p->alive) return;
    float sx = fabsf(g->stick_x) < 0.18f ? 0 : g->stick_x, sy = fabsf(g->stick_y) < 0.18f ? 0 : g->stick_y;
    p->angle = wrap(p->angle + sx * fabsf(sx) * 2.9f * dt);
    if (p->jump > 0) {
        p->jump = MAXF(0, p->jump - dt);
        const float t = p->jump / JUMP_TIME, top = p->in_bunker ? 0.12f : JUMP_HEIGHT; // sığınağın tavanı alçak
        p->z = 4 * top * t * (1 - t);
    } else p->z = 0;
    float before = g->door;
    char was = cell(g, (int)p->x, (int)p->y);
    if (p->slide > 0) {
        p->slide -= dt;
        float v = 6.2f * MAXF(0.35f, p->slide / 0.65f);
        move(g, p, g->slide_dx * v * dt, g->slide_dy * v * dt);
        // Kayma kapının altında biterse asker sıkışmaz, içeri kadar kayar
        if (p->slide <= 0 && cell(g, (int)p->x, (int)p->y) == 'D' && g->door > 0.12f) p->slide = 0.05f;
        p->moving = false;
    } else {
        float f = clampf(-sy + g->key_f, -1, 1), v = f * (f > 0 ? 2.9f : 2.0f), side = clampf(g->key_s, -1, 1) * 2.2f;
        p->moving = v != 0 || side != 0;
        if (p->moving) { p->walk += dt * 9; move(g, p, (cosf(p->angle) * v - sinf(p->angle) * side) * dt, (sinf(p->angle) * v + cosf(p->angle) * side) * dt); }
    }
    char now = cell(g, (int)p->x, (int)p->y);
    if (was != 'D' && now == 'D') g->door_slid = p->slide > 0 && before < 0.55f;
    if (was == 'D' && now == 'b' && g->door_slid && g->nuke > 0) {
        g->door_slid = false;
        award(g, A_DOOR); say(g, "KIL PAYI!", C_YELLOW);
        add_fx(g, FX_SPARK, 0, p->x, p->y, 0.4f);
    }
    // Nişan yardımı: oyuncu bakışını çevirmiyorken yakındaki düşmana hafifçe döner
    g->look_t -= dt;
    int e = visible_enemy(g, g->me, 11);
    if (e >= 0 && sx == 0 && g->look_t <= 0) {
        float a = wrap(atan2f(g->s[e].y - p->y, g->s[e].x - p->x) - p->angle);
        if (fabsf(a) < 0.3f) p->angle = wrap(p->angle + a * MINF(1, dt * 5));
    }
}

static void end_match(Game* g) {
    g->state = ST_END; g->was_down = true;
    int team = team_of(g->me), kills = g->p[g->me].kills;
    if (g->score[team] > g->score[!team]) {
        g->save.wins++; g->save.maps_won |= 1 << g->map_id;
        award(g, A_WIN);
        if (g->level == 2) award(g, A_HARD);
        if (g->save.maps_won == 7) award(g, A_MAPS);
    }
    if (kills > g->save.best_kills) { g->save.best_kills = kills; g->show_new_best = true; }
    g->save_dirty = true;
}

static void update_match(Game* g, float dt) {
    if ((g->time -= dt) <= 0) { end_match(g); return; }
    if ((g->field_t -= dt) <= 0) { // alanlar sırayla yenilenir, tek karede yük binmez
        g->field_t = 0.25f;
        static const uint8_t ORDER[4] = { 0, 1, 0, 1 };
        flood(g, ORDER[(int)(g->time * 4) & 3]);
        if (((int)(g->time * 4) & 7) == 0) flood(g, 2);
    }
    if (g->nuke > 0) {
        g->nuke -= dt;
        g->door = clampf(g->nuke / DOOR_TIME, 0, 1);
        if (g->nuke <= 0) detonate(g);
    } else if (g->door_reopen > 0) { g->door_reopen -= dt; if (g->door_reopen < 1) g->door = 1 - g->door_reopen; if (g->door_reopen <= 0) g->door = 1; }
    if (g->level > 0 && !g->red_nuke_done && g->time < 95 && g->nuke <= 0 && g->door_reopen <= 0) { g->red_nuke_done = true; launch_nuke(g, TEAM); }
    control_player(g, dt);
    for (int i = 0; i < SOLDIERS; i++) {
        Soldier* s = &g->s[i];
        s->muzzle -= dt;
        if (!s->alive) { if ((s->respawn -= dt) <= 0 && !(g->nuke > 0 && g->nuke < 4)) spawn(g, i); continue; }
        if (i != g->me && s->slide > 0) s->slide -= dt;
        if (is_human(g, i)) { if (s->hp < 100 && rnd(g) < dt * 3) s->hp++; human_fire(g, i, dt); continue; }
        update_bot(g, i, dt);
    }
    update_fx(g, dt);
}

// ---- Menü dokunuşları ----------------------------------------------------------------------
static bool hit(int x, int y, int bx, int by, int w, int h) { return x >= bx && x < bx + w && y >= by && y < by + h; }
static void menu_tap(Game* g, int x, int y) {
    switch (g->state) {
        case ST_MENU:
            if (hit(x, y, 40, 78, 116, 40)) { start_match(g); g->state = ST_PLAY; }
            else if (hit(x, y, 164, 78, 116, 40)) { g->net = NET_HOST; g->versus = false; g->address[0] = 0; g->state = ST_LOBBY; }
            else if (hit(x, y, 40, 124, 240, 32)) { g->map_id = (g->map_id + (x < 160 ? MAP_COUNT - 1 : 1)) % MAP_COUNT; int id = g->map_id; start_match(g); g->map_id = id; }
            else if (hit(x, y, 40, 160, 240, 32)) g->level = (g->level + (x < 160 ? 2 : 1)) % 3;
            else if (hit(x, y, 40, 198, 116, 34)) g->state = ST_ACH;
            else if (hit(x, y, 164, 198, 116, 34)) g->exit = true;
            break;
        case ST_ACH: g->state = ST_MENU; break;
        case ST_PAUSE:
            if (hit(x, y, 80, 90, 160, 42)) g->state = ST_PLAY;
            else if (hit(x, y, 80, 142, 160, 42)) { start_match(g); g->state = g->net == NET_HOST ? ST_LOBBY : ST_MENU; }
            break;
        case ST_END: if (hit(x, y, 30, 188, 126, 42)) { start_match(g); g->state = ST_PLAY; } else if (hit(x, y, 164, 188, 126, 42)) { start_match(g); g->state = g->net == NET_HOST ? ST_LOBBY : ST_MENU; } break;
        case ST_LOBBY:
#ifdef KUTU_WIFI
            if (hit(x, y, 222, 0, 98, 38)) { wifi_asked = true; break; }
#endif
            if (hit(x, y, 40, 150, 240, 34)) g->versus = !g->versus;
            else if (hit(x, y, 40, 194, 116, 38)) { g->net = NET_SOLO; g->state = ST_MENU; memset(g->joined, 0, sizeof(g->joined)); }
            else if (hit(x, y, 164, 194, 116, 38)) { start_match(g); g->state = ST_PLAY; }
            break;
        default: break;
    }
}

#ifdef HD
static bool hd_open(void);
static void hd_close(void);
#endif
Game* game_create(const SaveData* save, uint32_t seed, bool swapped) {
    Game* g = (Game*)calloc(1, sizeof(Game));
    if (!g) return NULL;
#ifdef HD
    if (!hd_open()) { free(g); return NULL; }
#endif
    g->rng = seed | 1; g->swapped = swapped; g->level = 1; g->toast = -1;
    if (save) g->save = *save;
#ifndef HD
    build_textures(g);
#endif
    start_match(g);
    g->was_down = true; // uygulamayı açan dokunuş menüye geçmesin
    return g;
}
void game_destroy(Game* g) {
#ifdef HD
    hd_close();
#endif
    free(g);
}
bool game_wants_exit(const Game* g) { return g->exit; }
#if defined(HD) && !defined(HD_KUCUK)
bool game_take_calibrate(Game* g) { bool v = g->exit; g->exit = false; return v; }
#endif
void game_set_fps(Game* g, int fps) { g->fps = fps; }
static const char* speed_note = "";
void game_set_speed_note(const char* text) { speed_note = text; }
bool game_take_save(Game* g, SaveData* save) {
    if (!g->save_dirty || g->state == ST_PLAY) return false; // SD karta oyun sırasında yazılmaz, takılma olmasın
    g->save_dirty = false; *save = g->save; return true;
}

// ---- Çok oyunculu --------------------------------------------------------------------------
// Kutu maçın sahibidir: can, para, vuruş ve botlar orada hesaplanır. Bağlanan oyuncu yalnız kendi
// askerini yürütür ve yerini bildirir; böylece ağ gecikmesi yürüyüşte hissedilmez.
// Kutu asker doğurunca veya yerini değiştirince spawn_seq artar, eski numaralı yer bilgisi sayılmaz.
enum { MSG_STATE = 0x51, MSG_INPUT = 0x52 };
typedef struct { uint8_t* p; } Out;
typedef struct { const uint8_t *p, *end; } In;
static void w8(Out* o, int v) { *o->p++ = (uint8_t)v; }
static void w16(Out* o, int v) { w8(o, v & 255); w8(o, (v >> 8) & 255); }
static int r8(In* i) { return i->p < i->end ? *i->p++ : 0; }
static int r16(In* i) { int a = r8(i); return a | (r8(i) << 8); }
static int angle_out(float a) { return (int)(a * 10000) & 0xFFFF; }
static float angle_in(int v) { return (int16_t)v / 10000.0f; }

bool game_is_host(const Game* g) { return g->net == NET_HOST; }
void game_set_address(Game* g, const char* a) { int i = 0; while (a[i] && i < (int)sizeof(g->address) - 1) { g->address[i] = a[i]; i++; } g->address[i] = 0; }
void game_set_far_code(Game* g, const char* c) { int i = 0; while (c[i] && i < 7) { g->far_code[i] = c[i]; i++; } g->far_code[i] = 0; }
int game_join(Game* g) {
    for (int k = 0; k < MAX_REMOTE; k++) if (!g->joined[k]) {
        g->joined[k] = true;
        int i = soldier_of(g, k);
        g->p[i].money = 300; g->p[i].kills = g->p[i].streak = 0; g->p[i].events = 0; g->p[i].spawn_seq++;
        return k;
    }
    return -1;
}
void game_leave(Game* g, int player) { g->joined[player] = false; } // askeri yine bot yönetir

/** Haritadaki sandıklar sırayla birer bit: duruyorsa 1 */
static uint32_t crates_out(const Game* g) {
    uint32_t bits = 0; int n = 0;
    for (int i = 0; i < MAP_N * MAP_N; i++) if (MAPS[g->map_id][i / MAP_N][i % MAP_N] == 'C') { if (g->map[i / MAP_N][i % MAP_N] == 'C') bits |= 1u << n; n++; }
    return bits;
}
static void crates_in(Game* g, uint32_t bits) {
    int n = 0;
    for (int i = 0; i < MAP_N * MAP_N; i++) if (MAPS[g->map_id][i / MAP_N][i % MAP_N] == 'C') g->map[i / MAP_N][i % MAP_N] = (bits >> n++) & 1 ? 'C' : '.';
}

int game_snapshot(Game* g, int player, uint8_t* out) {
    Out o = { out }; int me = soldier_of(g, player); Player* p = &g->p[me];
    w8(&o, MSG_STATE); w8(&o, g->state); w8(&o, (g->map_id + MAP_WIRE) | (g->level << 4)); w8(&o, me);
    w16(&o, (int)(MAXF(0, g->time) * 10)); w8(&o, MINF(255, g->score[0])); w8(&o, MINF(255, g->score[1]));
    w8(&o, (int)(g->nuke * 10)); w8(&o, (int)(g->door_reopen * 50)); w8(&o, g->ash);
    uint32_t crates = crates_out(g); w16(&o, (int)(crates & 0xFFFF)); w16(&o, (int)(crates >> 16));
    w16(&o, MINF(65535, p->money)); w8(&o, MINF(255, p->kills)); w8(&o, p->spawn_seq); w16(&o, p->events); p->events = 0;
    for (int i = 0; i < SOLDIERS; i++) {
        const Soldier* s = &g->s[i];
        w16(&o, (int)(s->x * 2048)); w16(&o, (int)(s->y * 2048)); w16(&o, angle_out(s->angle)); w8(&o, (int)MAXF(0, s->hp) | is_human(g, i) << 7); // en üst bit: gerçek oyuncu
        w8(&o, s->alive | (s->moving << 1) | ((s->slide > 0) << 2) | ((s->muzzle > 0) << 3) | (s->alive ? (int)clampf(s->z * 32, 0, 15) : (int)clampf(s->respawn * 4, 0, 15)) << 4); // üst 4 bit: ayaktaysa zıplama yüksekliği
    }
    uint8_t* count = o.p; w8(&o, 0);
    for (int i = 0; i < MAX_FX; i++) {
        const Fx* f = &g->fx[i];
        if (f->kind == FX_NONE) continue;
        (*count)++;
        w8(&o, i | (f->kind << 4)); w8(&o, f->owner); w16(&o, (int)(clampf(f->x, 0, MAP_N - .01f) * 2048)); w16(&o, (int)(clampf(f->y, 0, MAP_N - .01f) * 2048));
        w8(&o, (int)(f->z * 80)); w8(&o, (int)clampf(f->vx * 12, -127, 127)); w8(&o, (int)clampf(f->vy * 12, -127, 127));
        w8(&o, (int)(f->t * 25)); w8(&o, (int)(f->life * 25));
    }
    return (int)(o.p - out);
}

void game_input(Game* g, int player, const uint8_t* data, int size) {
    if (size != INPUT_SIZE || data[0] != MSG_INPUT || g->state != ST_PLAY) return;
    In n = { data + 1, data + size }; int i = soldier_of(g, player), seq = r8(&n), flags = r8(&n);
    float x = r16(&n) / 2048.0f, y = r16(&n) / 2048.0f, a = angle_in(r16(&n)); int b = r8(&n);
    Soldier* s = &g->s[i];
    if (seq == g->p[i].spawn_seq && s->alive && !solid(cell(g, (int)x, (int)y))) {
        s->x = x; s->y = y; s->angle = wrap(clampf(a, -4, 4)); s->moving = flags & 1; s->slide = flags & 2 ? 0.25f : 0; s->z = (flags >> 4) / 32.0f;
        s->in_bunker = cell(g, (int)x, (int)y) == 'b';
    }
    if (flags & 4) g->p[i].fire_t = FIRE_HOLD;
    for (int k = 0; k < 3; k++) if (b & (1 << k)) use_weapon(g, i, k);
    if (b & 16) g->p[i].money += 300;
    if (b & 32) g->p[i].money += 2000;
}

void game_start_client(Game* g) { g->net = NET_CLIENT; g->state = ST_LOBBY; }
void game_set_linked(Game* g, bool linked) { g->linked = linked; if (!linked) g->state = ST_LOBBY; }
bool game_is_playing(const Game* g) { return g->state == ST_PLAY; }
void game_walk(Game* g, float forward, float side) { g->key_f = forward; g->key_s = side; }
void game_button(Game* g, int b) { press_button(g, b); }
void game_fire(Game* g, bool on) { g->key_fire = on; if (on) g->fire_sent = true; } // kısa basış da gönderilir

void game_apply(Game* g, const uint8_t* data, int size) {
    In n = { data, data + size };
    if (size < 20 + SOLDIERS * 8 || size > SNAPSHOT_MAX || r8(&n) != MSG_STATE) return;
    int state = r8(&n), pick = r8(&n) - MAP_WIRE, me = r8(&n) & 7;
    if (state > ST_LOBBY || pick < 0 || (pick & 15) >= MAP_COUNT) return;
    bool started = state == ST_PLAY && g->state != ST_PLAY && g->state != ST_PAUSE, ended = state == ST_END && g->state != ST_END;
    g->me = me; g->level = pick >> 4;
    if (g->map_id != (pick & 15) || started) { g->map_id = pick & 15; start_match(g); g->p[me].spawn_seq = 0; started = true; }
    g->time = r16(&n) / 10.0f; g->score[0] = r8(&n); g->score[1] = r8(&n);
    g->nuke = r8(&n) / 10.0f; g->door_reopen = r8(&n) / 50.0f;
    bool ash = r8(&n); if (ash != g->ash) { g->ash = ash; build_palette(g); }
    uint32_t crates = (uint32_t)r16(&n); crates |= (uint32_t)r16(&n) << 16; crates_in(g, crates);
    g->p[me].money = r16(&n); g->p[me].kills = r8(&n);
    int seq = r8(&n), events = r16(&n); bool moved = started || seq != g->p[me].spawn_seq; g->p[me].spawn_seq = (uint8_t)seq;
    for (int i = 0; i < SOLDIERS; i++) {
        Soldier* s = &g->s[i];
        float x = r16(&n) / 2048.0f, y = r16(&n) / 2048.0f, a = angle_in(r16(&n)); int hp = r8(&n), f = r8(&n);
        g->humans = (uint8_t)((g->humans & ~(1 << i)) | (hp >> 7) << i); hp &= 127;
        g->net_x[i] = x; g->net_y[i] = y; g->net_a[i] = a;
        s->hp = (int8_t)MINF(100, hp); s->alive = f & 1; s->respawn = s->alive ? 0 : (float)(f >> 4) / 4;
        if (f & 8) s->muzzle = 0.08f;
        if (i == me ? moved : fabsf(s->x - x) + fabsf(s->y - y) > 2) { s->x = x; s->y = y; s->angle = a; if (i == me) g->eye = 0.5f; }
        if (i != me) { s->moving = f & 2; s->slide = f & 4 ? 0.3f : 0; s->z = s->alive ? (f >> 4) / 32.0f : 0; }
        s->in_bunker = cell(g, (int)s->x, (int)s->y) == 'b';
    }
    uint16_t seen = 0;
    for (int c = MINF(MAX_FX, r8(&n)); c > 0; c--) {
        int k = r8(&n), id = k & 15; if (id >= MAX_FX) return;
        Fx* f = &g->fx[id]; bool fresh = f->kind != (k >> 4);
        f->kind = (uint8_t)(k >> 4); f->owner = (uint8_t)(r8(&n) & 7); f->x = r16(&n) / 2048.0f; f->y = r16(&n) / 2048.0f;
        f->z = r8(&n) / 80.0f; f->vx = (int8_t)r8(&n) / 12.0f; f->vy = (int8_t)r8(&n) / 12.0f; f->t = r8(&n) / 25.0f; f->life = MAXF(0.04f, r8(&n) / 25.0f);
        if (fresh && f->kind == FX_BOOM) shake_from(g, f->x, f->y);
        seen |= (uint16_t)(1 << id);
    }
    for (int i = 0; i < MAX_FX; i++) if (!(seen & (1 << i))) g->fx[i].kind = FX_NONE;
    for (int e = 0; e <= EV_FLASH; e++) if (events & (1 << e)) local_event(g, e);
    if (started) say(g, team_of(me) ? "KIRMIZI TAKIMDASIN" : "MAVİ TAKIMDASIN", team_of(me) ? C_RED : C_BLUE);
    if (ended) end_match(g);
    g->state = state;
}

void game_message(Game* g, uint8_t* out) {
    const Soldier* s = &g->s[g->me]; Out o = { out };
    w8(&o, MSG_INPUT); w8(&o, g->p[g->me].spawn_seq); w8(&o, s->moving | ((s->slide > 0) << 1) | ((g->key_fire || g->fire_sent) << 2) | (int)clampf(s->z * 32, 0, 15) << 4);
    w16(&o, (int)(s->x * 2048)); w16(&o, (int)(s->y * 2048)); w16(&o, angle_out(s->angle)); w8(&o, g->buttons);
    g->buttons = 0; g->fire_sent = false;
}

/** Tarayıcıdaki oyun: kutudan gelen iki durumun arasını yumuşatarak doldurur */
static void update_client(Game* g, float dt) {
    g->time = MAXF(0, g->time - dt);
    if (g->nuke > 0) g->nuke = MAXF(0.01f, g->nuke - dt);
    if (g->door_reopen > 0) g->door_reopen = MAXF(0, g->door_reopen - dt);
    g->door = g->nuke > 0 ? clampf(g->nuke / DOOR_TIME, 0, 1) : g->door_reopen > 0 ? 1 - MINF(1, g->door_reopen) : 1;
    control_player(g, dt);
    float k = MINF(1, dt * 14);
    for (int i = 0; i < SOLDIERS; i++) {
        Soldier* s = &g->s[i];
        s->muzzle -= dt;
        if (i == g->me) continue;
        s->x += (g->net_x[i] - s->x) * k; s->y += (g->net_y[i] - s->y) * k; s->angle = wrap(s->angle + wrap(g->net_a[i] - s->angle) * k);
        if (s->moving) s->walk += dt * 7;
    }
    for (int i = 0; i < MAX_FX; i++) {
        Fx* f = &g->fx[i];
        f->t = MINF(f->t + dt, f->life);
        if (f->kind == FX_ROCKET) { f->x += f->vx * dt; f->y += f->vy * dt; }
        if (f->kind == FX_PLANE_BOMB) f->z = 2.6f * (1 - f->t / f->life) + 0.1f;
    }
}

void game_update(Game* g, float dt, bool down, int x, int y) {
    if (dt > 0.06f) dt = 0.06f;
    if (g->net == NET_CLIENT) { if (g->state == ST_PLAY) update_client(g, dt); else g->menu_angle += dt * 0.25f; }
    else if (g->state == ST_PLAY) { update_touch(g, dt, down, x, y); if (g->state == ST_PLAY) update_match(g, dt); }
    else {
        if (down && !g->was_down) menu_tap(g, x, y);
        g->menu_angle += dt * 0.25f;
        g->touch_kind = TK_NONE; g->stick_x = g->stick_y = 0;
    }
    g->was_down = down;
    g->flash = MAXF(0, g->flash - dt); g->shake = MAXF(0, g->shake - dt * 1.4f); g->hurt = MAXF(0, g->hurt - dt); g->msg_t -= dt;
    float want = !g->s[g->me].alive ? 0.12f : g->s[g->me].slide > 0 ? 0.2f : 0.5f;
    want += g->s[g->me].alive ? g->s[g->me].z : 0;
    g->eye += (want - g->eye) * MINF(1, dt * (g->s[g->me].z > 0 ? 30 : 12));
    if (g->toast >= 0) { if ((g->toast_t += dt) > 3) g->toast = -1; }
    else if (g->toast_queue) { int id = 0; while (!(g->toast_queue & (1 << id))) id++; g->toast_queue &= (uint16_t)~(1 << id); g->toast = id; g->toast_t = 0; }
}

// ---- 3B hazırlık ---------------------------------------------------------------------------
#ifdef HD
#define FOV 0.84f // yarım görüş açısının tanjantı; yukarı aşağı açı web'dekiyle yaklaşık aynı
#else
#define FOV 0.62f
#endif
#define WALL_H (SCR_W * 0.5f / FOV)

static int shade_of(float d) { int s = (int)(d * 0.95f); return s > SHADES - 1 ? SHADES - 1 : s; }

static void add_vis(Game* g, float x, float y, float size_w, float size_h, float z, int kind, int id) {
    float dx = x - g->cam_x, dy = y - g->cam_y;
    float depth = dx * g->cam_cos + dy * g->cam_sin, side = -dx * g->cam_sin + dy * g->cam_cos;
    if (depth < 0.25f || g->vis_count >= MAX_VIS) return;
    float k = WALL_H / depth;
    float cx = SCR_W / 2 + side * k, w = size_w * k, h = size_h * k;
    if (cx + w / 2 < 0 || cx - w / 2 > SCR_W || w < 1 || w > 1400) return;
    Vis v = { depth, (int16_t)cx, (int16_t)(g->horizon + (g->eye - z - size_h) * k), (int16_t)w, (int16_t)(h + 1), (uint8_t)kind, (uint8_t)id, (uint8_t)shade_of(depth) };
    int i = g->vis_count++;
    while (i > 0 && g->vis[i - 1].dist < depth) { g->vis[i] = g->vis[i - 1]; i--; } // uzaktan yakına
    g->vis[i] = v;
}
enum { VK_SOLDIER = 100 };
#ifdef HD
static int next_char(const char** s);
typedef struct Band Band;
static void circle(const Band* b, int cx, int cy, int r, int color, bool fill);
static void frame(const Band* b, int x, int y, int w, int h, int color);
static int sprite_color(const Game* g, const Vis* v, int u, int w);
static void dim(const Band* b, int x, int y, int w, int h);
struct Band { const Game* g; uint16_t* out; int y0, y1; };
#if defined(HD_KUCUK) && defined(ESP_PLATFORM)
#include <esp_heap_caps.h>
/** Zemin RAM'de hızlı çizilir ama yer azsa Wi-Fi'ye bırakılır, zemin flaştan okunur */
static void* hd_alloc(size_t n) { return heap_caps_get_free_size(MALLOC_CAP_8BIT) > 80000 ? malloc(n) : NULL; }
#elif !defined(hd_alloc)
#define hd_alloc malloc
#endif
#include "hd.h"
#endif

HOT void game_prepare(Game* g) {
    Soldier* p = &g->s[g->me];
    bool menu = g->state == ST_MENU || g->state == ST_ACH || g->state == ST_LOBBY;
    g->cam_x = menu ? 12.5f + cosf(g->menu_angle) * 1.2f : p->x; g->cam_y = menu ? 6.5f : p->y;
    g->cam_a = menu ? g->menu_angle : p->angle;
    g->cam_cos = cosf(g->cam_a); g->cam_sin = sinf(g->cam_a);
    float bob = p->moving && p->slide <= 0 && !menu ? sinf(p->walk) * 2.5f : 0;
#ifdef HD
    const int level = menu ? 6 : 15; // web'deki kamera biraz aşağı bakar
#else
    const int level = 6;
#endif
    g->horizon = SCR_H / 2 - level + (int)(bob + (rnd(g) - 0.5f) * 22 * g->shake);
#ifdef HD
    hd_prepare(g, menu);
#else
    float eye = menu ? 0.5f : g->eye;
    for (int x = 0; x < SCR_W; x++) {
        float cam = (x - SCR_W / 2) * (2.0f / SCR_W) * FOV;
        float rx = g->cam_cos - g->cam_sin * cam, ry = g->cam_sin + g->cam_cos * cam;
        int mx = (int)g->cam_x, my = (int)g->cam_y;
        float ix = fabsf(rx) < 1e-5f ? 1e5f : fabsf(1 / rx), iy = fabsf(ry) < 1e-5f ? 1e5f : fabsf(1 / ry);
        int stx = rx < 0 ? -1 : 1, sty = ry < 0 ? -1 : 1;
        float nx = (rx < 0 ? g->cam_x - mx : mx + 1 - g->cam_x) * ix, ny = (ry < 0 ? g->cam_y - my : my + 1 - g->cam_y) * iy;
        Column* c = &g->col[x];
        c->door_bottom = -1000; c->door_dist = 1e6f;
        int side = 0; float d = 0; char ch = '#';
        for (int k = 0; k < 64; k++) {
            if (nx < ny) { d = nx; nx += ix; mx += stx; side = 0; } else { d = ny; ny += iy; my += sty; side = 1; }
            ch = cell(g, mx, my);
            if (ch == 'D' && g->door < 0.99f && c->door_dist > 1e5f) { // yukarıdan inen kapı, altından arkası görünür
                c->door_dist = MAXF(d, 0.05f);
                float h = WALL_H / c->door_dist;
                c->door_bottom = (int16_t)clampf(g->horizon + h * eye - h * g->door, -900, 900);
                float w = side ? g->cam_x + d * rx : g->cam_y + d * ry;
                c->u = (uint8_t)((w - floorf(w)) * TEX); // arkadaki duvarın u'su az sonra üstüne yazılır; kapı deseni düşeyde değişir
                c->door_shade = (uint8_t)shade_of(d);
            }
            if (solid(ch)) break;
        }
        if (d < 0.05f) d = 0.05f;
        float h = WALL_H / d, w = side ? g->cam_x + d * rx : g->cam_y + d * ry;
        c->dist = d;
        c->top = (int16_t)clampf(g->horizon - h * (1 - eye), -6000, 6000);
        c->bottom = (int16_t)clampf(g->horizon + h * eye, -6000, 6000);
        c->u = (uint8_t)((w - floorf(w)) * TEX) & (TEX - 1);
        c->tex = (uint8_t)(tex_of(ch) | (side ? 0x80 : 0));
        c->shade = (uint8_t)shade_of(d);
    }
#endif
    g->vis_count = 0;
#ifdef HD
    const float body_w = 0.516f, body_h = 0.7375f, boom = 1.6f, saved_eye = g->eye;
    g->eye = hd.eye;
    hd_add_things(g, menu);
#else
    const float body_w = 0.52f, body_h = 0.72f, boom = 1;
#endif
    for (int i = 0; i < SOLDIERS; i++) {
        Soldier* s = &g->s[i];
        if (!s->alive || (i == g->me && !menu)) continue;
#ifdef HD
        add_vis(g, s->x, s->y, body_w, body_h, s->z - 0.03f, VK_SOLDIER, i);
#else
        add_vis(g, s->x, s->y, body_w, s->slide > 0 ? 0.36f : body_h, s->z, VK_SOLDIER, i);
#endif
    }
    for (int i = 0; i < MAX_FX; i++) {
        Fx* f = &g->fx[i]; float r = f->t / MAXF(f->life, 0.01f);
        switch (f->kind) {
            case FX_BOOM: { float s = f->vx * (0.5f + 0.7f * r); add_vis(g, f->x, f->y, s * boom, s * boom, 0, FX_BOOM, i); break; }
            case FX_ROCKET: add_vis(g, f->x, f->y, 0.22f, 0.22f, f->z - 0.1f, FX_ROCKET, i); break;
            case FX_PLANE_BOMB: add_vis(g, f->x, f->y, 0.6f, 0.9f, f->z, FX_PLANE_BOMB, i); break;
            case FX_RADIATION: add_vis(g, f->x, f->y, 3.2f, 0.7f, 0, FX_RADIATION, i); break;
            case FX_SPARK: add_vis(g, f->x, f->y, 0.25f, 0.25f, f->z, FX_SPARK, i); break;
            case FX_CORPSE: add_vis(g, f->x, f->y, 0.8f, 0.2f * (boom > 1 ? 1.7f : 1), 0, FX_CORPSE, i); break;
            default: break;
        }
    }
#ifdef HD
    g->eye = saved_eye;
#endif
}

// ---- Şerit çizimi --------------------------------------------------------------------------
#ifndef HD
typedef struct { const Game* g; uint16_t* out; int y0, y1; } Band;
#endif

HOT static void rect(const Band* b, int x, int y, int w, int h, int color) {
    int y2 = MINF(y + h, b->y1), x2 = MINF(x + w, SCR_W);
    uint16_t c = b->g->pal[color][0];
    for (int yy = MAXF(y, b->y0); yy < y2; yy++) for (int xx = MAXF(x, 0); xx < x2; xx++) b->out[(yy - b->y0) * SCR_W + xx] = c;
}
/** Alttaki görüntüyü yarı karartır; saydam panel etkisi verir */
HOT static void dim(const Band* b, int x, int y, int w, int h) {
    int y2 = MINF(y + h, b->y1), x2 = MINF(x + w, SCR_W);
    for (int yy = MAXF(y, b->y0); yy < y2; yy++) for (int xx = MAXF(x, 0); xx < x2; xx++) {
        uint16_t* p = &b->out[(yy - b->y0) * SCR_W + xx];
        uint16_t c = b->g->swapped ? (uint16_t)((*p << 8) | (*p >> 8)) : *p;
        c = (uint16_t)(((c >> 1) & 0x7BEF) - ((c >> 3) & 0x18E3));
        *p = b->g->swapped ? (uint16_t)((c << 8) | (c >> 8)) : c;
    }
}
static void frame(const Band* b, int x, int y, int w, int h, int color) {
    rect(b, x, y, w, 2, color); rect(b, x, y + h - 2, w, 2, color); rect(b, x, y, 2, h, color); rect(b, x + w - 2, y, 2, h, color);
}
static void circle(const Band* b, int cx, int cy, int r, int color, bool fill) {
    uint16_t c = b->g->pal[color][0];
    for (int y = MAXF(cy - r, b->y0); y <= cy + r && y < b->y1; y++) for (int x = MAXF(cx - r, 0); x <= cx + r && x < SCR_W; x++) {
        int d = (x - cx) * (x - cx) + (y - cy) * (y - cy);
        if (d <= r * r && (fill || d >= (r - 2) * (r - 2))) b->out[(y - b->y0) * SCR_W + x] = c;
    }
}
static int next_char(const char** s) { // UTF-8: yalnız 1 ve 2 baytlık harfler kullanılıyor
    int c = (uint8_t)*(*s)++;
    if (c >= 0xC0 && **s) c = ((c & 31) << 6) | ((uint8_t)*(*s)++ & 63);
    return c;
}
#ifdef HD
static int text_w(const char* s, int size) { return hd_text_w(s, size); }
static void text_at(const Band* b, int x, int y, const char* s, int size, int color) { hd_text(b, x, y, s, size, color); }
static void text(const Band* b, int x, int y, const char* s, int size, int color) { hd_text(b, x, y, s, size, color); }
#else
static int text_w(const char* s, int size) { int n = 0; while (*s) { next_char(&s); n++; } return n ? (n * 6 - 1) * size : 0; }
static void text_at(const Band* b, int x, int y, const char* s, int size, int color) {
    if (y >= b->y1 || y + 7 * size <= b->y0) return;
    uint16_t c = b->g->pal[color][0];
    for (; *s; x += 6 * size) {
        int code = next_char(&s);
        const Glyph* gl = NULL;
        for (int i = 0; i < FONT_COUNT; i++) if (FONT[i].code == code) { gl = &FONT[i]; break; }
        if (!gl) continue;
        for (int yy = MAXF(y, b->y0); yy < y + 7 * size && yy < b->y1; yy++) {
            int bits = gl->row[(yy - y) / size];
            for (int xx = 0; xx < 5 * size; xx++) if ((bits >> (4 - xx / size)) & 1 && x + xx >= 0 && x + xx < SCR_W) b->out[(yy - b->y0) * SCR_W + x + xx] = c;
        }
    }
}
static void text(const Band* b, int x, int y, const char* s, int size, int color) { text_at(b, x + size, y + size, s, size, C_BLACK); text_at(b, x, y, s, size, color); }
#endif
static void text_c(const Band* b, int cx, int y, const char* s, int size, int color) { text(b, cx - text_w(s, size) / 2, y, s, size, color); }

/** Nesnenin (u,v) noktasındaki rengi; 0 saydam. u,v 0..255 */
HOT static int sprite_color(const Game* g, const Vis* v, int u, int w) {
    if (v->kind == VK_SOLDIER) {
        const Soldier* s = &g->s[v->id];
        int x = u >> 4, y = w * 22 >> 8;
        const char* row = SPR_STAND[y];
        if (s->moving && y >= 16) { row = LEGS_WALK[y - 16]; if ((int)s->walk & 1) x = 15 - x; }
        if (s->muzzle > 0 && y >= 10 && y <= 13 && x >= 6 && x <= 9) return C_FIRE;
        int t = team_of(v->id);
        switch (row[x]) {
            case 'H': case 't': return t ? C_RED_D : C_BLUE_D;
            case 'T': return t ? C_RED : C_BLUE;
            case 'S': return C_SKIN; case 'K': return C_BLACK; case 'G': return C_GUN; case 'B': return C_BLACK;
            default: return 0;
        }
    }
    const Fx* f = &g->fx[v->id];
    int x = u - 128, y = w - 128, d = x * x + y * y;
    switch (v->kind) {
        case FX_BOOM: {
            float r = f->t / f->life; int lim = 16384 - ((u * 13 + w * 7) & 31) * 90;
            if (d > lim || d < (int)(r * r * 13000)) return 0;
            return d < 4000 ? C_WHITE : d < 8500 ? C_FIRE : d < 12500 ? C_ORANGE : C_RED;
        }
        case FX_ROCKET: return d < 3500 ? C_FIRE : d < 9000 ? C_ORANGE : d < 16000 ? C_GREY : 0;
        case FX_PLANE_BOMB:
            if (w < 110) { int k = x * x + (w - 110) * (w - 110) * 3 / 2; return k < 16000 ? (((u >> 5) & 1) ? C_RED : C_WHITE) : 0; }
            if (w < 160) return (abs(x) * 2 + (w - 110) * 4 > 200 && abs(x) * 2 + (w - 110) * 4 < 225) ? C_BLACK : 0;
            return x * x + (w - 208) * (w - 208) < 2100 ? (w > 200 && w < 214 ? C_YELLOW : C_GREEN_D) : 0;
        case FX_RADIATION: {
            int n = (u * 5 + (int)(f->t * 90) + ((w + (int)(f->t * 60)) * 3)) & 63;
            return (d < 16000 && n < 9 + (w >> 5)) ? (n & 1 ? C_GREEN : C_GREEN_D) : 0;
        }
        case FX_SPARK: return (d < 1800 || ((abs(x) < 14 || abs(y) < 14) && d < 14000)) ? C_FIRE : 0;
        case FX_CORPSE: return (w > 90 && d < 15000) ? (u < 60 ? C_SKIN : team_of(f->owner) ? C_RED_D : C_BLUE_D) : 0;
        default: return 0;
    }
}

#ifndef HD
HOT static void draw_world(const Band* b) {
    const Game* g = b->g;
    uint16_t* out = b->out;
    // Gökyüzü ve zemin: satır satır
    int turn = (int)(g->cam_a * 256);
    for (int y = b->y0; y < b->y1; y++) {
        uint16_t* row = out + (y - b->y0) * SCR_W;
        if (y < g->horizon) {
            uint16_t c = g->pal[C_SKY][clampf((y * 13) / MAXF(1, g->horizon), 0, 13) > 0 ? (y * 13) / g->horizon : 0];
            for (int x = 0; x < SCR_W; x++) row[x] = c;
            int up = g->horizon - y;
            if (up < 34) for (int x = 0; x < SCR_W; x++) { // uzaktaki tepeler
                int a = turn + x, h = 16 + ((abs(((a >> 1) & 127) - 64) + abs((a & 63) - 32)) >> 2);
                if (up < h) row[x] = g->pal[C_HILL][up < 6 ? 11 : 8];
            }
        } else {
            float dist = WALL_H * g->eye / (y - g->horizon + 1);
            int s = shade_of(dist);
            // Zemin deseni: gerçek harita konumundan damalı kareler
            float fx = g->cam_x + dist * (g->cam_cos + g->cam_sin * FOV), fy = g->cam_y + dist * (g->cam_sin - g->cam_cos * FOV);
            float k = dist * FOV * 2 / SCR_W;
            int32_t px = (int32_t)(fx * 1024), py = (int32_t)(fy * 1024), sx = (int32_t)(-g->cam_sin * k * 1024 * 16), sy = (int32_t)(g->cam_cos * k * 1024 * 16);
            uint16_t c1 = g->pal[C_FLOOR][s], c2 = g->pal[C_FLOOR2][s];
            px *= 16; py *= 16;
            for (int x = 0; x < SCR_W; x++) { row[x] = (((px >> 13) ^ (py >> 13)) & 1) ? c1 : c2; px += sx; py += sy; }
        }
    }
    // Duvarlar: sütun sütun
    for (int x = 0; x < SCR_W; x++) {
        const Column* c = &g->col[x];
        int a = MAXF(c->top, b->y0), e = MINF(c->bottom, b->y1);
        if (a < e) {
            const uint8_t* t = g->tex[c->tex & 0x7F] + c->u;
            const int add = c->tex & 0x80 ? C_COUNT : 0;
            int32_t step = (TEX << 16) / MAXF(1, c->bottom - c->top), v = (a - c->top) * step;
            uint16_t* p = out + (a - b->y0) * SCR_W + x;
            for (int y = a; y < e; y++, p += SCR_W, v += step) *p = g->pal[t[((v >> 16) & (TEX - 1)) * TEX] + add][c->shade];
        }
    }
    for (int i = 0; i < g->vis_count; i++) { // uzaktan yakına; kapının arkasında kalan kısım atlanır
        const Vis* v = &g->vis[i];
        int x0 = v->cx - v->w / 2, left = MAXF(0, x0), right = MINF(SCR_W, x0 + v->w);
        int a = MAXF(v->top, b->y0), e = MINF(v->top + v->h, b->y1);
        if (a >= e) continue;
        for (int x = left; x < right; x++) {
            const Column* c = &g->col[x];
            if (c->dist < v->dist) continue;
            int from = c->door_dist < v->dist ? MAXF(a, c->door_bottom) : a;
            int u = (x - x0) * 256 / v->w;
            for (int y = from; y < e; y++) {
                int k = sprite_color(g, v, u, (y - v->top) * 255 / v->h);
                if (k) out[(y - b->y0) * SCR_W + x] = g->pal[k][v->shade];
            }
        }
    }
    for (int x = 0; x < SCR_W; x++) { // yukarıdan inen sığınak kapısı
        const Column* c = &g->col[x];
        if (c->door_bottom <= b->y0) continue;
        float h = WALL_H / c->door_dist; int top = (int)(g->horizon - h * (1 - g->eye)), e = MINF(c->door_bottom, b->y1);
        for (int y = MAXF(top, b->y0); y < e; y++) {
            int v = 15 - (int)((c->door_bottom - 1 - y) * TEX / h); // alt kenarı her zaman uyarı şeritli
            out[(y - b->y0) * SCR_W + x] = g->pal[g->tex[T_DOOR][clampf(v, 0, 15) > 0 ? v * TEX + (x >> 3 & 15) : (x >> 3 & 15)]][MINF(c->door_shade, 6)];
        }
    }
}

#endif

/** Patlamadan sonra gökte büyüyen mantar bulutu */
#ifndef HD
static void draw_mushroom(const Band* b) {
    for (int i = 0; i < MAX_FX; i++) if (b->g->fx[i].kind == FX_MUSHROOM) {
        float r = MINF(1, b->g->fx[i].t / 2.5f); int cy = b->g->horizon - 10 - (int)(70 * r);
        rect(b, 160 - (int)(10 + 8 * r), cy, (int)(20 + 16 * r), b->g->horizon - cy, C_ORANGE);
        circle(b, 160, cy, (int)(16 + 24 * r), C_ORANGE, true); circle(b, 130, cy + 8, (int)(10 + 16 * r), C_RED, true);
        circle(b, 190, cy + 8, (int)(10 + 16 * r), C_RED, true); circle(b, 160, cy - 6, (int)(8 + 16 * r), C_FIRE, true);
    }
}

#endif
/** Gerçek arkadaşların üstünde sarı ok ve uzaklık: duvarın arkasında da görünür, ekran dışındaysa kenarda durur */
static void draw_friends(const Band* b) {
    const Game* g = b->g;
    for (int i = 0; i < SOLDIERS; i++) {
        const Soldier* s = &g->s[i];
        if (i == g->me || !s->alive || team_of(i) != team_of(g->me) || !is_human(g, i)) continue;
        const float dx = s->x - g->cam_x, dy = s->y - g->cam_y;
        const float depth = dx * g->cam_cos + dy * g->cam_sin, side = -dx * g->cam_sin + dy * g->cam_cos;
        int x, y = 74, dir = 0; // dir: -1 sol, 1 sağ, 0 aşağı
        if (depth > 0.25f && fabsf(side) * WALL_H / depth < SCR_W / 2 - 14) {
            x = SCR_W / 2 + (int)(side * WALL_H / depth);
            y = (int)clampf(g->horizon - 0.32f * WALL_H / depth - 10, 44, 150);
        } else { dir = side < 0 ? -1 : 1; x = dir < 0 ? 12 : SCR_W - 74; }
        for (int k = -1; k < 7; k++) { // önce siyah kenar, sonra sarı üçgen
            const int r = 7 - k, e = 6 - k;
            if (dir) { rect(b, x + dir * k, y - r, 1, r * 2 + 1, C_BLACK); if (k >= 0 && e > 0) rect(b, x + dir * k, y - e + 1, 1, e * 2 - 1, C_YELLOW); }
            else { rect(b, x - r, y + k, r * 2 + 1, 1, C_BLACK); if (k >= 0 && e > 0) rect(b, x - e + 1, y + k, e * 2 - 1, 1, C_YELLOW); }
        }
        char t[12]; char* q = put_int(t, (int)(dist2d(s->x - g->s[g->me].x, s->y - g->s[g->me].y))); put_str(q, "M");
        if (dir) text(b, dir < 0 ? x + 6 : x - 8 - text_w(t, 1), y - 4, t, 1, C_YELLOW); else text_c(b, x, y - 13, t, 1, C_YELLOW);
    }
}

static void draw_hud(const Band* b) {
    const Game* g = b->g; const Soldier* p = &g->s[g->me];
    if (p->alive) draw_friends(b);
    const int money = g->p[g->me].money;
    char t[40], *q;
#ifdef HD
    hd_minimap(b);
    enum { BAR_Y = 7 + MAP_N * 2 }; // can ve para mini haritanın altında
#else
    const int top_x = 6;
    // Silah
    if (p->alive && p->slide <= 0) {
        int gx = 176, gy = 192 + (int)(p->moving ? sinf(p->walk * 0.5f) * 4 : 0) + (p->muzzle > 0 ? 5 : 0);
        if (p->muzzle > 0) { circle(b, gx - 5, gy - 6, 11, C_ORANGE, true); circle(b, gx - 5, gy - 6, 6, C_FIRE, true); }
        rect(b, gx - 9, gy, 9, 50, C_GUN); rect(b, gx - 6, gy - 6, 3, 8, C_BLACK); rect(b, gx - 13, gy + 16, 22, 40, C_GREY); rect(b, gx - 10, gy + 20, 4, 30, team_of(g->me) ? C_RED : C_BLUE);
        rect(b, gx + 4, gy + 30, 18, 26, C_SKIN);
    }
#endif
#ifdef HD
    if (p->alive) hd_aim(b, 160, 120);
#else
    // Nişangah
    rect(b, 159, 106, 2, 6, C_WHITE); rect(b, 159, 116, 2, 6, C_WHITE); rect(b, 151, 113, 6, 2, C_WHITE); rect(b, 163, 113, 6, 2, C_WHITE);
    dim(b, 96, 0, 128, 24);
#endif
    // Üst: skor ve süre
    put_int(t, g->score[0]); text_c(b, 114, 5, t, 2, C_BLUE);
    put_int(t, g->score[1]); text_c(b, 206, 5, t, 2, C_RED);
    int left = (int)g->time; q = put_int(t, left / 60); *q++ = ':'; *q++ = (char)('0' + left % 60 / 10); *q++ = (char)('0' + left % 60 % 10); *q = 0;
    text_c(b, 160, 5, t, 2, C_WHITE);
    q = put_int(t, money); put_str(q, "$"); 
#ifdef HD
    text(b, 4, BAR_Y + 11, t, 1, C_YELLOW);
    rect(b, 2, BAR_Y, 68, 9, C_BLACK); rect(b, 4, BAR_Y + 2, 64 * MAXF(0, p->hp) / 100, 5, p->hp > 35 ? C_GREEN : C_RED);
#else
    text(b, top_x, 6, t, 2, C_YELLOW);
    // Can
    rect(b, 6, 26, 74, 9, C_BLACK); rect(b, 8, 28, 70 * MAXF(0, p->hp) / 100, 5, p->hp > 35 ? C_GREEN : C_RED);
#endif
    // Duraklat
    if (g->net != NET_CLIENT) { rect(b, 297, 5, 6, 16, C_BLACK); rect(b, 305, 5, 6, 16, C_BLACK); rect(b, 298, 6, 4, 14, C_WHITE); rect(b, 306, 6, 4, 14, C_WHITE); }
    // Yön çubuğu
#ifdef HD
    hd_ring(b, STICK_X, STICK_Y, STICK_R);
    hd_ring(b, STICK_X + (int)((g->stick_x + g->key_s) * 28), STICK_Y + (int)((g->stick_y - g->key_f) * 28), 15);
#else
    circle(b, STICK_X, STICK_Y, STICK_R, C_WHITE, false);
    circle(b, STICK_X + (int)((g->stick_x + g->key_s) * 28), STICK_Y + (int)((g->stick_y - g->key_f) * 28), 14, C_WHITE, true);
#endif
    // Düğmeler
    static const char* const NAME[4] = { "ROKET", "UÇAK", "NÜKLEER", "KAY" };
    static const char* const COST[3] = { "100$", "500$", "2500$" };
#ifdef HD
    static const uint8_t EDGE[6] = { C_ORANGE, C_GREEN, C_YELLOW, C_BLUE, C_GREEN, C_RED };
    for (int i = 0; i < 6; i++) {
        const int x = SPOT[i].x, y = SPOT[i].y; const bool ok = i > 2 || money >= PRICE[i], held = i == 5 && (g->touch_kind == TK_FIRE || g->key_fire);
        hd_button(b, x, y, SPOT[i].r, held ? C_YELLOW : ok ? EDGE[i] : C_CONC2, i == 5 ? C_RED_D : C_BLACK, i == 5 ? 9 : 7);
        text_c(b, x, i < 3 ? y - 10 : y - (i == 4 ? 5 : 8), i < 4 ? NAME[i] : i == 4 ? "ZIPLA" : "ATEŞ", i < 3 || i == 4 ? 1 : 2, ok ? C_WHITE : C_CONC2);
        if (i < 3) text_c(b, x, y + 2, COST[i], 1, ok ? C_YELLOW : C_CONC2);
    }
#else
    for (int i = 0; i < 4; i++) {
        int y = BTN_Y + i * BTN_STEP; bool ok = i == 3 || money >= PRICE[i];
        dim(b, BTN_X, y, BTN_W, BTN_H);
        frame(b, BTN_X, y, BTN_W, BTN_H, ok ? (i == 0 ? C_ORANGE : i == 1 ? C_GREEN : i == 2 ? C_YELLOW : C_BLUE) : C_GREY);
        text_c(b, BTN_X + BTN_W / 2, y + (i == 3 ? 13 : 9), NAME[i], i == 3 ? 2 : 1, ok ? C_WHITE : C_CONC2);
        if (i < 3) text_c(b, BTN_X + BTN_W / 2, y + 23, COST[i], 1, ok ? C_YELLOW : C_CONC2);
    }
    dim(b, FIRE_X, FIRE_Y, FIRE_W, FIRE_H); frame(b, FIRE_X, FIRE_Y, FIRE_W, FIRE_H, g->touch_kind == TK_FIRE || g->key_fire ? C_YELLOW : C_RED);
    text_c(b, FIRE_X + FIRE_W / 2, FIRE_Y + 22, "ATEŞ", 2, g->touch_kind == TK_FIRE || g->key_fire ? C_YELLOW : C_WHITE);
    dim(b, JUMP_X, JUMP_Y, BTN_W - 4, BTN_H); frame(b, JUMP_X, JUMP_Y, BTN_W - 4, BTN_H, C_GREEN);
    text_c(b, JUMP_X + BTN_W / 2 - 2, JUMP_Y + 17, "ZIPLA", 1, C_WHITE);
#endif
    // Siren
    if (g->nuke > 0) {
        if (((int)(g->nuke * 3)) & 1) { rect(b, 0, 0, 320, 3, C_RED); rect(b, 0, 237, 320, 3, C_RED); rect(b, 0, 0, 3, 240, C_RED); rect(b, 317, 0, 3, 240, C_RED); }
        put_int(t, (int)g->nuke + 1); text_c(b, 160, 28, t, 4, g->nuke < 4 ? C_RED : C_YELLOW);
        // Sığınağın yönü
        float best = 1e9f, ba = 0;
        for (int y = 0; y < MAP_N; y++) for (int x = 0; x < MAP_N; x++) if (g->map[y][x] == 'D') {
            float dx = x + 0.5f - p->x, dy = y + 0.5f - p->y, d = dist2d(dx, dy);
            if (d < best) { best = d; ba = wrap(atan2f(dy, dx) - p->angle); }
        }
        if (p->in_bunker) text_c(b, 160, 62, "GÜVENDESİN", 2, C_GREEN);
        else {
            q = put_str(t, ba < -0.35f ? "< " : ""); q = put_str(q, "SIĞINAK "); q = put_int(q, (int)best); put_str(q, ba > 0.35f ? "M >" : "M");
            text_c(b, 160, 62, t, 1, C_WHITE);
            if (g->nuke < 3.2f && best < 5) text_c(b, 160, 78, "KAY!", 3, C_YELLOW);
        }
    }
    if (!p->alive) { q = put_str(t, "DOĞUŞ: "); put_int(q, (int)MAXF(0, p->respawn) + 1); text_c(b, 160, 128, t, 2, C_WHITE); }
    if (g->msg_t > 0) text_c(b, 160, 142 - (int)(g->msg_t > 2 ? (g->msg_t - 2) * 60 : 0), g->msg, 2, g->msg_color);
    if (g->hurt > 0) { int w = 3 + (int)(g->hurt * 14); rect(b, 0, 0, w, 240, C_RED); rect(b, 320 - w, 0, w, 240, C_RED); }
}

static void button(const Band* b, int x, int y, int w, int h, const char* s, int size, int color) {
#ifdef HD
    hd_panel(b, x, y, w, h, color, C_BLACK);
#else
    rect(b, x + 3, y + 3, w, h, C_BLACK); rect(b, x, y, w, h, color); rect(b, x, y, w, 3, C_WHITE);
#endif
    text_c(b, x + w / 2, y + (h - 7 * size) / 2 + 1, s, size, C_WHITE);
}
static void draw_menu(const Band* b) {
    const Game* g = b->g; char t[40], *q;
#ifndef HD
    dim(b, 0, 0, 320, 72);
    text_c(b, 160, 10, "NÜKLEER SAVAŞI", 3, C_YELLOW);
#endif
    q = put_str(t, "GALİBİYET "); q = put_int(q, g->save.wins); q = put_str(q, "   REKOR "); put_int(q, g->save.best_kills);
#ifdef HD
    q = put_str(t, "GALİBİYET "); put_int(q, g->save.wins); text(b, 6, 8, t, 1, C_WHITE);
    q = put_str(t, "REKOR "); put_int(q, g->save.best_kills); text(b, 262, 8, t, 1, C_WHITE);
#else
    text_c(b, 160, 50, t, 1, C_WHITE);
#endif
    button(b, 40, 78, 116, 40, "OYNA", 3, C_GREEN_D); button(b, 164, 78, 116, 40, "BİRLİKTE", 2, C_ORANGE);
    const char* rows[2] = { MAP_NAME[g->map_id], LEVEL_NAME[g->level] };
    for (int i = 0; i < 2; i++) {
        int y = 124 + i * 36;
        
#ifdef HD
        hd_panel(b, 40, y, 240, 32, C_PANEL, i ? C_RED : C_BLUE);
#else
        rect(b, 40, y, 240, 32, C_PANEL); frame(b, 40, y, 240, 32, i ? C_RED : C_BLUE);
#endif

        text(b, 50, y + 9, "<", 2, C_YELLOW); text(b, 260, y + 9, ">", 2, C_YELLOW); text_c(b, 160, y + 9, rows[i], 2, C_WHITE);
    }
    button(b, 40, 198, 116, 34, "BAŞARIM", 2, C_BLUE_D); 
#if defined(HD) && !defined(HD_KUCUK)
    button(b, 164, 198, 116, 34, "DOKUNMA", 2, C_RED_D);
    if (*note) { rect(b, 0, 0, 320, 20, C_RED_D); text_c(b, 160, 6, note, 1, C_WHITE); } // önceki kapanışın nedeni
#else
    button(b, 164, 198, 116, 34, "ÇIKIŞ", 2, C_RED_D);
#endif

}
#ifdef KUTU_WIFI
#include "wifi_ekran.h"
bool game_take_wifi(Game* g) { (void)g; bool v = wifi_asked; wifi_asked = false; return v; }
#endif
/** Oyun kodu: 0 + adresin son iki sayısı (0-65535). Aynı ağdaki oyun buradan kutunun adresini bulur. */
static bool room_code(const char* address, char* out) {
    int part[4] = { 0 }, k = 0;
    for (; *address && *address != ':'; address++) { if (*address == '.') { if (++k > 3) return false; } else part[k] = part[k] * 10 + (*address - '0'); }
    if (k != 3) return false;
    int v = part[2] * 256 + part[3];
    for (int i = 5; i >= 0; i--) { out[i] = (char)('0' + v % 10); v /= 10; }
    out[6] = 0;
    return true;
}
static void draw_lobby(const Band* b) {
    const Game* g = b->g; char t[60], *q = t; int n = 1; (void)q;
    for (int i = 0; i < MAX_REMOTE; i++) n += g->joined[i];
    dim(b, 0, 0, 320, 240); dim(b, 0, 0, 320, 240);
    if (g->net == NET_CLIENT) {
        text_c(b, 160, 50, "NÜKLEER SAVAŞI", 3, C_YELLOW);
        text_c(b, 160, 110, g->linked ? "ODADASIN!" : "BAĞLANIYOR...", 3, g->linked ? C_GREEN : C_WHITE);
        if (g->linked) text_c(b, 160, 150, "KUTUDA BAŞLAT'A BASILINCA BAŞLAR", 1, C_WHITE);
        return;
    }
    char code[8]; const bool ready = room_code(g->address, code);
#ifdef KUTU_WIFI
    text_c(b, 116, 8, "BİRLİKTE", 3, C_YELLOW); button(b, 222, 4, 94, 30, "WI-FI", 2, C_BLUE_D);
    text(b, 8, 45, "AĞ:", 1, C_CONC); ascii_text(b, 34, 38, wifi_name, C_WHITE);
    if (*wifi_password) { text(b, 170, 45, "ŞİFRE:", 1, C_CONC); ascii_text(b, 216, 38, wifi_password, C_WHITE); }
    const char* waiting = *wifi_password ? "AĞ AÇILIYOR..." : "WI-FI'YE BAĞLANIYOR...";
#else
    text_c(b, 160, 8, "BİRLİKTE OYNA", 3, C_YELLOW);
    text_c(b, 160, 42, "AYNI WI-FI'DEKİ OYUNA BU KODU YAZ:", 1, C_WHITE);
    const char* waiting = "WI-FI BAĞLI DEĞİL";
#endif
#ifdef HD
#ifdef KUTU_WIFI
    const bool far = ready && !*wifi_password; // kutunun kendi ağında internet yok
#else
    const bool far = ready;
#endif
    if (far) {
        rect(b, 8, 56, 148, 42, C_PANEL); frame(b, 8, 56, 148, 42, C_YELLOW); text_c(b, 82, 60, "AYNI WI-FI KODU", 1, C_WHITE); text_c(b, 82, 72, code, 3, C_GREEN);
        rect(b, 164, 56, 148, 42, C_PANEL); frame(b, 164, 56, 148, 42, C_BLUE); text_c(b, 238, 60, "UZAKTAN KOD", 1, C_WHITE);
        if (*g->far_code) text_c(b, 238, 72, g->far_code, 3, C_GREEN); else text_c(b, 238, 78, "İNTERNET ARANIYOR", 1, C_YELLOW);
    } else
#endif
    {
        rect(b, 20, 60, 280, 36, C_PANEL); frame(b, 20, 60, 280, 36, C_YELLOW);
        put_str(put_str(t, "KOD: "), code); text_c(b, 160, ready ? 67 : 71, ready ? t : waiting, ready ? 3 : 2, ready ? C_GREEN : C_WHITE);
    }
#ifdef KUTU_WIFI
    if (!ready || *wifi_password) text_c(b, 160, 101, wifi_note, 1, C_YELLOW);
    else
#endif
    if (ready) { put_str(put_str(t, "TARAYICIDAN: "), g->address); text_c(b, 160, 102, t, 1, C_WHITE); }
    put_str(put_int(put_str(t, "OYUNCU: "), n), "/4  (GERİSİ BOT)"); text_c(b, 160, 122, t, 2, C_WHITE);
    rect(b, 40, 150, 240, 34, C_PANEL); frame(b, 40, 150, 240, 34, g->versus ? C_RED : C_BLUE);
    text_c(b, 160, 160, g->versus ? "KARŞI KARŞIYA" : "AYNI TAKIM", 2, C_WHITE);
    button(b, 40, 194, 116, 38, "GERİ", 2, C_RED_D); button(b, 164, 194, 116, 38, "BAŞLAT", 2, C_GREEN_D);
}
static void draw_ach(const Band* b) {
    const Game* g = b->g; int n = 0; char t[24], *q;
    rect(b, 0, 0, 320, 240, C_PANEL);
    for (int i = 0; i < ACH_COUNT; i++) {
        bool got = g->save.achievements & (1 << i); n += got;
        int x = 8 + (i & 1) * 154, y = 34 + (i / 2) * 38;
        rect(b, x, y, 150, 34, got ? C_GREEN_D : C_GUN);
        circle(b, x + 14, y + 17, 9, got ? C_YELLOW : C_GREY, true); text_at(b, x + 12, y + 14, got ? "!" : "?", 1, C_BLACK);
        text(b, x + 28, y + 7, ACH_NAME[i], 1, C_WHITE); text(b, x + 28, y + 20, ACH_INFO[i], 1, got ? C_FIRE : C_CONC2);
    }
    q = put_str(t, "BAŞARIMLAR "); q = put_int(q, n); put_str(q, "/10"); text_c(b, 160, 10, t, 2, C_YELLOW);
    text_c(b, 160, 228, "GERİ DÖNMEK İÇİN DOKUN", 1, C_WHITE);
}
static void draw_end(const Band* b) {
    const Game* g = b->g; char t[40], *q; int a = g->score[0], r = g->score[1], won = team_of(g->me) ? r - a : a - r;
    dim(b, 0, 0, 320, 240); dim(b, 0, 0, 320, 240);
    text_c(b, 160, 22, won > 0 ? "ZAFER!" : won < 0 ? "KAYBETTİN" : "BERABERE", won > 0 ? 5 : 4, won > 0 ? C_YELLOW : won < 0 ? C_RED : C_WHITE);
    put_int(t, a); text_c(b, 100, 78, t, 5, C_BLUE); text_c(b, 160, 88, "-", 3, C_WHITE); put_int(t, r); text_c(b, 220, 78, t, 5, C_RED);
    q = put_str(t, "SENİN ELEMEN: "); put_int(q, g->p[g->me].kills); text_c(b, 160, 132, t, 2, C_WHITE);
    if (g->show_new_best) text_c(b, 160, 158, "YENİ REKOR!", 2, C_GREEN);
    if (g->net == NET_CLIENT) { text_c(b, 160, 200, "YENİ MAÇ KUTUDAN BAŞLAR", 1, C_WHITE); return; }
    button(b, 30, 188, 126, 42, "TEKRAR", 2, C_GREEN_D); button(b, 164, 188, 126, 42, "MENÜ", 2, C_BLUE_D);
}
static void draw_toast(const Band* b) {
    const Game* g = b->g; float t = g->toast_t;
    float k = t < 0.3f ? t / 0.3f : t > 2.7f ? (3 - t) / 0.3f : 1;
    int y = (int)(-44 + 48 * k);
    rect(b, 62, y, 196, 40, C_PANEL); frame(b, 62, y, 196, 40, C_YELLOW);
    circle(b, 84, y + 20, 12, C_YELLOW, true); circle(b, 84, y + 20, 8, C_ORANGE, true); text_at(b, 82, y + 17, "!", 1, C_BLACK);
    text(b, 104, y + 8, "BAŞARIM! +300$", 1, C_YELLOW); text(b, 104, y + 21, ACH_NAME[g->toast], 2, C_WHITE);
    if (t < 1.2f) for (int i = 0; i < 8; i++) { // saçılan yıldızlar
        float a = i * 0.785f, r = t * 70; rect(b, 84 + (int)(cosf(a) * r), y + 20 + (int)(sinf(a) * r + t * t * 40), 3, 3, i & 1 ? C_FIRE : C_WHITE);
    }
}

void game_render(Game* g, uint16_t* out, int y0, int y1) {
    Band b = { g, out, y0, y1 };
#ifdef HD
    if (g->state == ST_MENU || g->state == ST_LOBBY) hd_menu_back(&b);
    else if (g->state != ST_ACH) hd_world(&b);
#else
    if (g->state != ST_ACH) { draw_world(&b); draw_mushroom(&b); }
#endif
    switch (g->state) {
        case ST_MENU: draw_menu(&b); break;
        case ST_ACH: draw_ach(&b); break;
        case ST_PLAY: draw_hud(&b); break;
        case ST_PAUSE:
            dim(&b, 0, 0, 320, 240); text_c(&b, 160, 44, "DURAKLADI", 4, C_YELLOW);
            if (g->net == NET_CLIENT) break;
            button(&b, 80, 90, 160, 42, "DEVAM", 2, C_GREEN_D); button(&b, 80, 142, 160, 42, "MENÜ", 2, C_RED_D);
            if (g->fps) { char t[72]; put_str(put_str(put_int(t, g->fps), " FPS  "), speed_note); text_c(&b, 160, 200, t, 1, C_WHITE); }
            break;
        case ST_END: draw_end(&b); break;
        case ST_LOBBY: draw_lobby(&b); break;
        default: break;
    }
    if (g->toast >= 0) draw_toast(&b);
    if (g->flash > 0) { // nükleer parlama: beyazdan görüntüye satır satır döner
        uint16_t w = g->pal[C_WHITE][0]; int keep = (int)((1 - MINF(1, g->flash)) * 16);
        for (int i = 0; i < (y1 - y0) * SCR_W; i++) if ((((i + y0 * SCR_W) * 7 + (i + y0 * SCR_W) / SCR_W * 5) & 15) >= keep) out[i] = w;
    }
}
