// Nükleer Savaşı Mini - oyun mantığı ve çizim
//
// Görüntü "ışın atma" (raycasting) ile çizilir: ekranın her sütunu için haritaya bir ışın atılır,
// duvara olan uzaklık sütunun boyunu verir. ESP32'de ekran kartı olmadığı için bu yöntem seçildi.
#include "game.h"
#include "font.h"
#include "maps.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

#define PI 3.14159265f
#define MAXF(a, b) ((a) > (b) ? (a) : (b))
#define MINF(a, b) ((a) < (b) ? (a) : (b))

enum { SOLDIERS = 8, TEAM = 4, MAX_FX = 12, SHADES = 16, TEX = 16, MAX_VIS = 24 };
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
    int8_t hp, target, last_hit_by;
    bool alive, moving, in_bunker;
} Soldier;
enum { FX_NONE, FX_BOOM, FX_ROCKET, FX_PLANE_BOMB, FX_RADIATION, FX_SPARK, FX_MUSHROOM, FX_CORPSE };
typedef struct { uint8_t kind, owner; float x, y, z, vx, vy, t, life; } Fx;
typedef struct { float dist; int16_t cx, top, w, h; uint8_t kind, id, shade; } Vis;
enum { ST_MENU, ST_ACH, ST_PLAY, ST_PAUSE, ST_END };
enum { A_FIRST, A_STREAK, A_BOMB, A_AIR, A_NUKE, A_SHELTER, A_DOOR, A_WIN, A_HARD, A_MAPS };
static const char* const ACH_NAME[ACH_COUNT] = { "İLK KAN", "5'Lİ SERİ", "BOMBACI", "HAVA DESTEĞİ", "NÜKLEER GÜÇ",
    "SIĞINAKTA", "SON SANİYE", "ZAFER", "ZOR ZAFER", "GEZGİN" };
static const char* const ACH_INFO[ACH_COUNT] = { "BİR DÜŞMAN ELE", "ÖLMEDEN 5 ELEME", "ROKETLE ELE", "UÇAK BOMBASIYLA ELE",
    "BÜYÜK BOMBAYI AT", "NÜKLEERDEN KURTUL", "KAPANAN KAPIDAN KAY", "BİR MAÇ KAZAN", "ZOR MODDA KAZAN", "3 HARİTADA KAZAN" };
static const char* const MAP_NAME[MAP_COUNT] = { "YIKIK KASABA", "ÇÖL KARAKOLU", "KAR LİMANI" };
static const char* const LEVEL_NAME[3] = { "KOLAY", "NORMAL", "ZOR" };

struct Game {
    uint16_t pal[C_COUNT * 2][SHADES]; // ikinci yarı: duvarların gölgeli yüzü
    uint8_t tex[6][TEX * TEX];
    char map[MAP_N][MAP_N];
    uint8_t field[3][MAP_N * MAP_N]; // 0: maviye, 1: kırmızıya, 2: sığınağa uzaklık
    uint16_t queue[MAP_N * MAP_N];
    Column col[SCR_W];
    Soldier s[SOLDIERS];
    Fx fx[MAX_FX];
    Vis vis[MAX_VIS];
    int vis_count;
    uint32_t rng;
    bool swapped, ash, exit, save_dirty, show_new_best;
    SaveData save;
    int state, map_id, level, money, score[2], kills, streak, fps;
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
static int tex_of(char c) {
    switch (c) { case 'W': return T_WINDOW; case 'C': return T_CRATE; case 'K': return T_STEEL; case 'B': return T_BUNKER; default: return T_WALL; }
}
static char cell(const Game* g, int x, int y) { return (x < 0 || y < 0 || x >= MAP_N || y >= MAP_N) ? '#' : g->map[y][x]; }
static bool solid(char c) { return c == '#' || c == 'W' || c == 'C' || c == 'K' || c == 'B'; }

static void award(Game* g, int id) {
    if (g->save.achievements & (1 << id)) return;
    g->save.achievements |= 1 << id;
    g->toast_queue |= (uint16_t)(1 << id);
    g->money += 300;
    g->save_dirty = true;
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
    s->hp = 100; s->alive = true; s->slide = 0; s->target = -1; s->last_hit_by = -1; s->fire_cd = 0.8f;
    s->angle = team_of(i) ? -PI * 0.75f : PI * 0.25f;
    if (i == 0) { g->eye = 0.5f; g->hurt = 0; }
}

static void start_match(Game* g) {
    for (int y = 0; y < MAP_N; y++) memcpy(g->map[y], MAPS[g->map_id][y], MAP_N);
    memset(g->s, 0, sizeof(g->s)); memset(g->fx, 0, sizeof(g->fx));
    g->ash = false; build_palette(g);
    for (int i = 0; i < SOLDIERS; i++) spawn(g, i);
    g->money = 300; g->score[0] = g->score[1] = g->kills = g->streak = 0;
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
        if (killer == 0) {
            g->kills++; g->streak++; g->money += 100;
            say(g, "ELEDİN! +100$", C_YELLOW);
            award(g, A_FIRST);
            if (g->streak >= 5) award(g, A_STREAK);
            if (weapon == 1) award(g, A_BOMB);
            if (weapon == 2) award(g, A_AIR);
        }
    }
    if (victim == 0) { g->streak = 0; say(g, "ELENDİN!", C_RED); }
}
static void damage(Game* g, int victim, int by, int amount, int weapon) {
    Soldier* v = &g->s[victim];
    if (!v->alive || (team_of(by) == team_of(victim))) return;
    v->last_hit_by = (int8_t)by;
    if (victim == 0) { g->hurt = 0.5f; if (g->level == 0) amount = amount * 6 / 10; }
    if (v->hp <= amount) kill(g, victim, by, weapon); else v->hp = (int8_t)(v->hp - amount);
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
    float d = dist2d(g->s[0].x - x, g->s[0].y - y);
    g->shake = MAXF(g->shake, clampf(1.2f - d / 10, 0, 1));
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
    say(g, by == 0 ? "BÜYÜK BOMBA YOLDA!" : "SIĞINAĞA KOŞ!", C_ORANGE);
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
            else shoot_at(g, i, s->target, HIT[lv] * clampf(1.25f - dist / 12, 0.3f, 1) * (g->s[s->target].slide > 0 ? 0.4f : 1), 9 + (int)(rnd(g) * 7));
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
    g->flash = 1.6f; g->shake = 1.5f; g->nuke = 0; g->door = 0; g->door_reopen = 3;
    // Kapının tam altında kalan içeri alınır
    for (int i = 0; i < SOLDIERS; i++) {
        Soldier* s = &g->s[i];
        if (s->alive && cell(g, (int)s->x, (int)s->y) == 'D') { s->x = (int)s->x + (cell(g, (int)s->x + 1, (int)s->y) == 'b' ? 1.5f : -0.5f); s->in_bunker = true; }
    }
    bool safe = g->s[0].alive && g->s[0].in_bunker;
    for (int i = 0; i < SOLDIERS; i++) if (g->s[i].alive && !g->s[i].in_bunker) kill(g, i, g->nuke_owner, 3);
    if (safe) { award(g, A_SHELTER); say(g, "KURTULDUN!", C_GREEN); }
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
enum { TK_NONE, TK_STICK, TK_LOOK, TK_BUTTON };
enum { STICK_X = 58, STICK_Y = 180, STICK_R = 46, BTN_X = 262, BTN_W = 56, BTN_H = 41, BTN_Y = 58, BTN_STEP = 45 };

static void press_button(Game* g, int b) {
    Soldier* p = &g->s[0];
    if (!p->alive) return;
    if (b == 3) {
        if (p->slide > 0) return;
        p->slide = 0.65f;
        g->slide_dx = cosf(p->angle); g->slide_dy = sinf(p->angle);
        return;
    }
    static const int PRICE[3] = { PRICE_SMALL, PRICE_AIR, PRICE_NUKE };
    if (b == 2 && (g->nuke > 0 || g->door_reopen > 0)) { say(g, "BOMBA ZATEN YOLDA", C_WHITE); return; }
    if (g->money < PRICE[b]) { say(g, "PARAN YETMİYOR", C_RED); return; }
    g->money -= PRICE[b];
    if (b == 0) { fire_rocket(g, 0); p->muzzle = 0.15f; }
    else if (b == 1) { // bakılan yöne, ilk engelin önüne düşer
        float x = p->x, y = p->y;
        for (int k = 0; k < 45; k++) {
            float nx = x + g->cam_cos * 0.2f, ny = y + g->cam_sin * 0.2f;
            char c = cell(g, (int)nx, (int)ny);
            if (solid(c) || c == 'D') break;
            x = nx; y = ny;
        }
        int e = visible_enemy(g, 0, 10);
        if (e >= 0 && fabsf(wrap(atan2f(g->s[e].y - p->y, g->s[e].x - p->x) - p->angle)) < 0.45f) { x = g->s[e].x; y = g->s[e].y; }
        add_fx(g, FX_PLANE_BOMB, 0, x, y, 1.6f);
        say(g, "UÇAK GELİYOR!", C_YELLOW);
    } else { launch_nuke(g, 0); award(g, A_NUKE); }
}

static void update_touch(Game* g, float dt, bool down, int x, int y) {
    bool begin = down && !g->was_down;
    if (begin) {
        g->last_x = x;
        if (x >= BTN_X - 4 && y >= BTN_Y - 3) { g->touch_kind = TK_BUTTON; press_button(g, MINF(3, (y - BTN_Y + 3) / BTN_STEP)); }
        else if (x > 280 && y < 30) { g->touch_kind = TK_BUTTON; g->state = ST_PAUSE; }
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
        if ((g->coast -= dt) <= 0 || g->touch_kind != TK_BUTTON) g->stick_y *= MAXF(0, 1 - dt * (g->coast > 0 ? 3 : 14));
    }
    if (g->touch_kind == TK_LOOK) {
        int dx = x - g->last_x;
        if (dx > -60 && dx < 60) g->s[0].angle = wrap(g->s[0].angle + dx * 0.011f);
        g->last_x = x;
    }
}

static void update_player(Game* g, float dt) {
    Soldier* p = &g->s[0];
    if (!p->alive) return;
    float sx = fabsf(g->stick_x) < 0.18f ? 0 : g->stick_x, sy = fabsf(g->stick_y) < 0.18f ? 0 : g->stick_y;
    p->angle = wrap(p->angle + sx * fabsf(sx) * 2.9f * dt);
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
        float v = -sy * (sy < 0 ? 2.9f : 2.0f);
        p->moving = v != 0;
        if (p->moving) { p->walk += dt * 9; move(g, p, cosf(p->angle) * v * dt, sinf(p->angle) * v * dt); }
    }
    char now = cell(g, (int)p->x, (int)p->y);
    if (was != 'D' && now == 'D') g->door_slid = p->slide > 0 && before < 0.55f;
    if (was == 'D' && now == 'b' && g->door_slid && g->nuke > 0) {
        g->door_slid = false;
        if (!(g->save.achievements & (1 << A_DOOR))) g->money += 1700;
        award(g, A_DOOR); say(g, "KIL PAYI!", C_YELLOW);
        add_fx(g, FX_SPARK, 0, p->x, p->y, 0.4f);
    }
    // Nişan yardımı ve kendiliğinden ateş
    p->fire_cd -= dt;
    int e = visible_enemy(g, 0, 11);
    if (e >= 0) {
        Soldier* t = &g->s[e];
        float d = dist2d(t->x - p->x, t->y - p->y), a = wrap(atan2f(t->y - p->y, t->x - p->x) - p->angle);
        if (fabsf(a) < 0.3f && sx == 0 && g->touch_kind != TK_LOOK) p->angle = wrap(p->angle + a * MINF(1, dt * 5));
        if (fabsf(a) < 0.05f + 0.28f / d && p->fire_cd <= 0) {
            p->fire_cd = 0.17f;
            shoot_at(g, 0, e, 0.85f, 14);
        }
    }
}

static void end_match(Game* g) {
    g->state = ST_END; g->was_down = true;
    if (g->score[0] > g->score[1]) {
        g->save.wins++; g->save.maps_won |= 1 << g->map_id;
        award(g, A_WIN);
        if (g->level == 2) award(g, A_HARD);
        if (g->save.maps_won == 7) award(g, A_MAPS);
    }
    if (g->kills > g->save.best_kills) { g->save.best_kills = g->kills; g->show_new_best = true; }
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
    update_player(g, dt);
    for (int i = 0; i < SOLDIERS; i++) {
        Soldier* s = &g->s[i];
        s->muzzle -= dt;
        if (!s->alive) { if ((s->respawn -= dt) <= 0 && !(g->nuke > 0 && g->nuke < 4)) spawn(g, i); continue; }
        if (i == 0) { if (s->hp < 100 && rnd(g) < dt * 4 && g->hurt <= 0) s->hp++; continue; }
        if (s->slide > 0) s->slide -= dt;
        update_bot(g, i, dt);
    }
    update_fx(g, dt);
}

// ---- Menü dokunuşları ----------------------------------------------------------------------
static bool hit(int x, int y, int bx, int by, int w, int h) { return x >= bx && x < bx + w && y >= by && y < by + h; }
static void menu_tap(Game* g, int x, int y) {
    switch (g->state) {
        case ST_MENU:
            if (hit(x, y, 90, 78, 140, 40)) { start_match(g); g->state = ST_PLAY; }
            else if (hit(x, y, 40, 124, 240, 32)) { g->map_id = (g->map_id + (x < 160 ? MAP_COUNT - 1 : 1)) % MAP_COUNT; int id = g->map_id; start_match(g); g->map_id = id; }
            else if (hit(x, y, 40, 160, 240, 32)) g->level = (g->level + (x < 160 ? 2 : 1)) % 3;
            else if (hit(x, y, 40, 198, 116, 34)) g->state = ST_ACH;
            else if (hit(x, y, 164, 198, 116, 34)) g->exit = true;
            break;
        case ST_ACH: g->state = ST_MENU; break;
        case ST_PAUSE:
            if (hit(x, y, 80, 90, 160, 42)) g->state = ST_PLAY;
            else if (hit(x, y, 80, 142, 160, 42)) { start_match(g); g->state = ST_MENU; }
            break;
        case ST_END: if (hit(x, y, 30, 188, 126, 42)) { start_match(g); g->state = ST_PLAY; } else if (hit(x, y, 164, 188, 126, 42)) { start_match(g); g->state = ST_MENU; } break;
        default: break;
    }
}

Game* game_create(const SaveData* save, uint32_t seed, bool swapped) {
    Game* g = (Game*)calloc(1, sizeof(Game));
    if (!g) return NULL;
    g->rng = seed | 1; g->swapped = swapped; g->level = 1; g->toast = -1;
    if (save) g->save = *save;
    build_textures(g); start_match(g);
    g->was_down = true; // uygulamayı açan dokunuş menüye geçmesin
    return g;
}
void game_destroy(Game* g) { free(g); }
bool game_wants_exit(const Game* g) { return g->exit; }
void game_set_fps(Game* g, int fps) { g->fps = fps; }
bool game_take_save(Game* g, SaveData* save) {
    if (!g->save_dirty || g->state == ST_PLAY) return false; // SD karta oyun sırasında yazılmaz, takılma olmasın
    g->save_dirty = false; *save = g->save; return true;
}

void game_update(Game* g, float dt, bool down, int x, int y) {
    if (dt > 0.06f) dt = 0.06f;
    if (g->state == ST_PLAY) { update_touch(g, dt, down, x, y); if (g->state == ST_PLAY) update_match(g, dt); }
    else {
        if (down && !g->was_down) menu_tap(g, x, y);
        g->menu_angle += dt * 0.25f;
        g->touch_kind = TK_NONE; g->stick_x = g->stick_y = 0;
    }
    g->was_down = down;
    g->flash = MAXF(0, g->flash - dt); g->shake = MAXF(0, g->shake - dt * 1.4f); g->hurt = MAXF(0, g->hurt - dt); g->msg_t -= dt;
    float want = !g->s[0].alive ? 0.12f : g->s[0].slide > 0 ? 0.2f : 0.5f;
    g->eye += (want - g->eye) * MINF(1, dt * 12);
    if (g->toast >= 0) { if ((g->toast_t += dt) > 3) g->toast = -1; }
    else if (g->toast_queue) { int id = 0; while (!(g->toast_queue & (1 << id))) id++; g->toast_queue &= (uint16_t)~(1 << id); g->toast = id; g->toast_t = 0; }
}

// ---- 3B hazırlık ---------------------------------------------------------------------------
#define FOV 0.62f // yarım görüş açısının tanjantı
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

void game_prepare(Game* g) {
    Soldier* p = &g->s[0];
    bool menu = g->state == ST_MENU || g->state == ST_ACH;
    g->cam_x = menu ? 12.5f + cosf(g->menu_angle) * 1.2f : p->x; g->cam_y = menu ? 6.5f : p->y;
    g->cam_a = menu ? g->menu_angle : p->angle;
    g->cam_cos = cosf(g->cam_a); g->cam_sin = sinf(g->cam_a);
    float bob = p->moving && p->slide <= 0 && !menu ? sinf(p->walk) * 2.5f : 0;
    g->horizon = SCR_H / 2 - 6 + (int)(bob + (rnd(g) - 0.5f) * 22 * g->shake);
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
    g->vis_count = 0;
    for (int i = 0; i < SOLDIERS; i++) {
        Soldier* s = &g->s[i];
        if (!s->alive || (i == 0 && !menu)) continue;
        add_vis(g, s->x, s->y, 0.52f, s->slide > 0 ? 0.36f : 0.72f, 0, VK_SOLDIER, i);
    }
    for (int i = 0; i < MAX_FX; i++) {
        Fx* f = &g->fx[i]; float r = f->t / MAXF(f->life, 0.01f);
        switch (f->kind) {
            case FX_BOOM: { float s = f->vx * (0.5f + 0.7f * r); add_vis(g, f->x, f->y, s, s, 0, FX_BOOM, i); break; }
            case FX_ROCKET: add_vis(g, f->x, f->y, 0.22f, 0.22f, f->z - 0.1f, FX_ROCKET, i); break;
            case FX_PLANE_BOMB: add_vis(g, f->x, f->y, 0.6f, 0.9f, f->z, FX_PLANE_BOMB, i); break;
            case FX_RADIATION: add_vis(g, f->x, f->y, 3.2f, 0.7f, 0, FX_RADIATION, i); break;
            case FX_SPARK: add_vis(g, f->x, f->y, 0.25f, 0.25f, f->z, FX_SPARK, i); break;
            case FX_CORPSE: add_vis(g, f->x, f->y, 0.8f, 0.2f, 0, FX_CORPSE, i); break;
            default: break;
        }
    }
}

// ---- Şerit çizimi --------------------------------------------------------------------------
typedef struct { const Game* g; uint16_t* out; int y0, y1; } Band;

static void rect(const Band* b, int x, int y, int w, int h, int color) {
    int y2 = MINF(y + h, b->y1), x2 = MINF(x + w, SCR_W);
    uint16_t c = b->g->pal[color][0];
    for (int yy = MAXF(y, b->y0); yy < y2; yy++) for (int xx = MAXF(x, 0); xx < x2; xx++) b->out[(yy - b->y0) * SCR_W + xx] = c;
}
/** Alttaki görüntüyü yarı karartır; saydam panel etkisi verir */
static void dim(const Band* b, int x, int y, int w, int h) {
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
static void text_c(const Band* b, int cx, int y, const char* s, int size, int color) { text(b, cx - text_w(s, size) / 2, y, s, size, color); }

/** Nesnenin (u,v) noktasındaki rengi; 0 saydam. u,v 0..255 */
static int sprite_color(const Game* g, const Vis* v, int u, int w) {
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

static void draw_world(const Band* b) {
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

/** Patlamadan sonra gökte büyüyen mantar bulutu */
static void draw_mushroom(const Band* b) {
    for (int i = 0; i < MAX_FX; i++) if (b->g->fx[i].kind == FX_MUSHROOM) {
        float r = MINF(1, b->g->fx[i].t / 2.5f); int cy = b->g->horizon - 10 - (int)(70 * r);
        rect(b, 160 - (int)(10 + 8 * r), cy, (int)(20 + 16 * r), b->g->horizon - cy, C_ORANGE);
        circle(b, 160, cy, (int)(16 + 24 * r), C_ORANGE, true); circle(b, 130, cy + 8, (int)(10 + 16 * r), C_RED, true);
        circle(b, 190, cy + 8, (int)(10 + 16 * r), C_RED, true); circle(b, 160, cy - 6, (int)(8 + 16 * r), C_FIRE, true);
    }
}

static void draw_hud(const Band* b) {
    const Game* g = b->g; const Soldier* p = &g->s[0];
    char t[40], *q;
    // Silah
    if (p->alive && p->slide <= 0) {
        int gx = 176, gy = 192 + (int)(p->moving ? sinf(p->walk * 0.5f) * 4 : 0) + (p->muzzle > 0 ? 5 : 0);
        if (p->muzzle > 0) { circle(b, gx - 5, gy - 6, 11, C_ORANGE, true); circle(b, gx - 5, gy - 6, 6, C_FIRE, true); }
        rect(b, gx - 9, gy, 9, 50, C_GUN); rect(b, gx - 6, gy - 6, 3, 8, C_BLACK); rect(b, gx - 13, gy + 16, 22, 40, C_GREY); rect(b, gx - 10, gy + 20, 4, 30, C_BLUE);
        rect(b, gx + 4, gy + 30, 18, 26, C_SKIN);
    }
    // Nişangah
    rect(b, 159, 106, 2, 6, C_WHITE); rect(b, 159, 116, 2, 6, C_WHITE); rect(b, 151, 113, 6, 2, C_WHITE); rect(b, 163, 113, 6, 2, C_WHITE);
    // Üst: skor ve süre
    dim(b, 96, 0, 128, 24);
    put_int(t, g->score[0]); text_c(b, 114, 5, t, 2, C_BLUE);
    put_int(t, g->score[1]); text_c(b, 206, 5, t, 2, C_RED);
    int left = (int)g->time; q = put_int(t, left / 60); *q++ = ':'; *q++ = (char)('0' + left % 60 / 10); *q++ = (char)('0' + left % 60 % 10); *q = 0;
    text_c(b, 160, 5, t, 2, C_WHITE);
    q = put_int(t, g->money); put_str(q, "$"); text(b, 6, 6, t, 2, C_YELLOW);
    // Can
    rect(b, 6, 26, 74, 9, C_BLACK); rect(b, 8, 28, 70 * MAXF(0, p->hp) / 100, 5, p->hp > 35 ? C_GREEN : C_RED);
    // Duraklat
    dim(b, 288, 0, 32, 26); rect(b, 298, 6, 4, 14, C_WHITE); rect(b, 306, 6, 4, 14, C_WHITE);
    // Yön çubuğu
    circle(b, STICK_X, STICK_Y, STICK_R, C_WHITE, false);
    circle(b, STICK_X + (int)(g->stick_x * 28), STICK_Y + (int)(g->stick_y * 28), 14, C_WHITE, true);
    // Düğmeler
    static const char* const NAME[4] = { "ROKET", "UÇAK", "NÜKLEER", "KAY" };
    static const char* const COST[3] = { "100$", "500$", "2500$" };
    static const int PRICE[3] = { PRICE_SMALL, PRICE_AIR, PRICE_NUKE };
    for (int i = 0; i < 4; i++) {
        int y = BTN_Y + i * BTN_STEP; bool ok = i == 3 || g->money >= PRICE[i];
        dim(b, BTN_X, y, BTN_W, BTN_H);
        frame(b, BTN_X, y, BTN_W, BTN_H, ok ? (i == 0 ? C_ORANGE : i == 1 ? C_GREEN : i == 2 ? C_YELLOW : C_BLUE) : C_GREY);
        text_c(b, BTN_X + BTN_W / 2, y + (i == 3 ? 13 : 9), NAME[i], i == 3 ? 2 : 1, ok ? C_WHITE : C_CONC2);
        if (i < 3) text_c(b, BTN_X + BTN_W / 2, y + 23, COST[i], 1, ok ? C_YELLOW : C_CONC2);
    }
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
    rect(b, x + 3, y + 3, w, h, C_BLACK); rect(b, x, y, w, h, color); rect(b, x, y, w, 3, C_WHITE);
    text_c(b, x + w / 2, y + (h - 7 * size) / 2 + 1, s, size, C_WHITE);
}
static void draw_menu(const Band* b) {
    const Game* g = b->g; char t[40], *q;
    dim(b, 0, 0, 320, 72);
    text_c(b, 160, 10, "NÜKLEER SAVAŞI", 3, C_YELLOW);
    q = put_str(t, "GALİBİYET "); q = put_int(q, g->save.wins); q = put_str(q, "   REKOR "); put_int(q, g->save.best_kills);
    text_c(b, 160, 50, t, 1, C_WHITE);
    button(b, 90, 78, 140, 40, "OYNA", 3, C_GREEN_D);
    const char* rows[2] = { MAP_NAME[g->map_id], LEVEL_NAME[g->level] };
    for (int i = 0; i < 2; i++) {
        int y = 124 + i * 36;
        rect(b, 40, y, 240, 32, C_PANEL); frame(b, 40, y, 240, 32, i ? C_RED : C_BLUE);
        text(b, 50, y + 9, "<", 2, C_YELLOW); text(b, 260, y + 9, ">", 2, C_YELLOW); text_c(b, 160, y + 9, rows[i], 2, C_WHITE);
    }
    button(b, 40, 198, 116, 34, "BAŞARIM", 2, C_BLUE_D); button(b, 164, 198, 116, 34, "ÇIKIŞ", 2, C_RED_D);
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
    const Game* g = b->g; char t[40], *q; int a = g->score[0], r = g->score[1];
    dim(b, 0, 0, 320, 240); dim(b, 0, 0, 320, 240);
    text_c(b, 160, 22, a > r ? "ZAFER!" : a < r ? "KAYBETTİN" : "BERABERE", 5 - (a < r) - (a == r), a > r ? C_YELLOW : a < r ? C_RED : C_WHITE);
    put_int(t, a); text_c(b, 100, 78, t, 5, C_BLUE); text_c(b, 160, 88, "-", 3, C_WHITE); put_int(t, r); text_c(b, 220, 78, t, 5, C_RED);
    q = put_str(t, "SENİN ELEMEN: "); put_int(q, g->kills); text_c(b, 160, 132, t, 2, C_WHITE);
    if (g->show_new_best) text_c(b, 160, 158, "YENİ REKOR!", 2, C_GREEN);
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
    if (g->state != ST_ACH) { draw_world(&b); draw_mushroom(&b); }
    switch (g->state) {
        case ST_MENU: draw_menu(&b); break;
        case ST_ACH: draw_ach(&b); break;
        case ST_PLAY: draw_hud(&b); break;
        case ST_PAUSE:
            dim(&b, 0, 0, 320, 240); text_c(&b, 160, 44, "DURAKLADI", 4, C_YELLOW);
            button(&b, 80, 90, 160, 42, "DEVAM", 2, C_GREEN_D); button(&b, 80, 142, 160, 42, "MENÜ", 2, C_RED_D);
            if (g->fps) { char t[12]; put_str(put_int(t, g->fps), " FPS"); text_c(&b, 160, 200, t, 1, C_WHITE); }
            break;
        case ST_END: draw_end(&b); break;
        default: break;
    }
    if (g->toast >= 0) draw_toast(&b);
    if (g->flash > 0) { // nükleer parlama: beyazdan görüntüye satır satır döner
        uint16_t w = g->pal[C_WHITE][0]; int keep = (int)((1 - MINF(1, g->flash)) * 16);
        for (int i = 0; i < (y1 - y0) * SCR_W; i++) if ((((i + y0 * SCR_W) * 7 + (i + y0 * SCR_W) / SCR_W * 5) & 15) >= keep) out[i] = w;
    }
}
