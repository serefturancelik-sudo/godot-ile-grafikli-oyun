// Yüksek kaliteli çizim: yalnız HD tanımlıyken derlenir (tek başına çalışan ESP32 yazılımı ve onun tarayıcı sayfası).
// Resimler orijinal oyunun modellerinden çekildi (tests/esp32_resim.gd), veri.bin içinde flaşta durur.
// Küçük sürümden farkları: arkadan kamera, farklı boyda binalar, dokulu zemin, gökyüzü resmi, 8 yönlü askerler.
#pragma once
#include "veri.h"

typedef struct { uint32_t offset; uint16_t w, h; } Image;
static const uint8_t* assets;
void game_set_assets(const uint8_t* data) { assets = data; }
static const char *wifi_name = "", *wifi_password = "";
void game_set_wifi(const char* name, const char* password) { wifi_name = name; wifi_password = password; } // şifre boşsa: evdeki ağdayız
static const char* wifi_note = "";
void game_set_wifi_note(const char* text) { wifi_note = text; }
bool game_own_wifi(void) { return *wifi_password; }
static const char* note = "";
void game_set_note(const char* text) { note = text; } // menünün altında görünen uyarı
const int CALIBRATION[3][2] = { { 30, 30 }, { 290, 120 }, { 100, 210 } };
static const Image* image(int id) { return (const Image*)(const void*)(assets + 8) + id; }
static const uint8_t* pixels(int id) { return assets + image(id)->offset; }

#ifdef HD_KUCUK // Tactility'nin içindeki sürüm: resimler yarı boyda, çizim belleği yalnız oyun açıkken ayrılır
enum { DOKU_BIT = 6, GOK_BOL = 2 };
#else
enum { DOKU_BIT = 7, GOK_BOL = 1 };
#endif
enum { DOKU = 1 << DOKU_BIT }; // duvar ve zemin resimlerinin boyu
#ifdef HD_KUCUK // Tactility'den kalan bellek az: daha az sis tonu, daha küçük parça kaydı
enum { FOG = 8, SEGS = 6 };
#define FOG_STEP 0.4f
typedef uint16_t SegDist; // 1/1000 kare
#define TO_SEG(d) ((uint16_t)clampf((d) * 1000, 1, 65535))
#define FROM_SEG(v) ((v) * 0.001f)
#else
enum { FOG = 12, SEGS = 7 };
#define FOG_STEP 0.62f
typedef float SegDist;
#define TO_SEG(d) (d)
#define FROM_SEG(v) (v)
#endif
enum { MIPS = DOKU_BIT - 2 };
enum { SEG_WALL, SEG_TOP, SEG_CEILING, SEG_DOOR };
enum { W_A, W_B, W_BUNKER, W_DOOR, W_CRATE, W_CONTAINER, W_SAND }; // duvar türleri
enum { G_GROUND, G_ROAD, G_CONCRETE };
#define BUNKER_H 1.1f
#define CRATE_H 0.66f
#define CONTAINER_H 0.82f
#define SAND_H 0.36f

/** top: 1/8 nokta; kenar noktası arkasıyla karışsın diye kesri de saklanır */
typedef struct { SegDist dist; int16_t top, bottom; uint8_t kind : 3, tex : 5, u, shade, low; } Segment; // low: kapı ağzının yüksekliği, 1/200
#define TOP_Y(s) (((s)->top + 7) >> 3)
typedef struct { uint8_t count; Segment s[SEGS]; } Ray;
typedef struct {
    uint16_t wall[FOG * 2][256]; // haritanın renkleri: uzaklığa göre sise karışır; ikinci yarı gölgeli yüz
    uint16_t sprite[FOG][256];
    uint16_t sky[256];
    uint8_t ground[MAP_N * MAP_N], height[MAP_N * MAP_N]; // height: binanın katı, 0 ise bina değil
    uint8_t ruined[MAP_N * MAP_N];
    uint8_t* floor_ram[2];
    const uint8_t* floor[3];
    int loaded, roof, shadow_y;
    float eye, back;
#ifdef HD_KUCUK
    Ray* ray; // ayrı parça: bellekte 50 KB'lık tek boşluk bulunmayabilir
#else
    Ray ray[SCR_W];
#endif
    uint16_t horizon_x[SCR_W]; // gökyüzü resminin sütunu, 1/32
} HdState;
#ifdef HD_KUCUK
static HdState* hd_state;
#define hd (*hd_state)
#else
static HdState hd_static;
#define hd hd_static
#endif
/** Çizim belleğini ayırır. Yer yoksa false. */
static bool hd_open(void) {
#ifdef HD_KUCUK
    if (!hd_state) hd_state = calloc(1, sizeof(HdState));
    if (hd_state && !hd.ray) hd.ray = calloc(SCR_W, sizeof(Ray));
    if (!hd_state || !hd.ray) { free(hd_state); hd_state = NULL; return false; }
#endif
    hd.loaded = -1;
    return true;
}
static void hd_close(void) {
#ifdef HD_KUCUK
    if (!hd_state) return;
    free(hd.floor_ram[0]); free(hd.floor_ram[1]); free(hd.ray);
    free(hd_state); hd_state = NULL;
#endif
}

static uint16_t unswap(const Game* g, uint16_t c) { return g->swapped ? (uint16_t)((c << 8) | (c >> 8)) : c; }
/** k/16 oranında b karıştırır */
HOT static uint16_t mix(const Game* g, uint16_t a, uint16_t b, int k) {
    a = unswap(g, a); b = unswap(g, b);
    uint32_t x = (a | (uint32_t)a << 16) & 0x07E0F81F, y = (b | (uint32_t)b << 16) & 0x07E0F81F;
    x = ((x * (32 - k * 2) + y * (k * 2)) >> 5) & 0x07E0F81F;
    return unswap(g, (uint16_t)(x | x >> 16));
}
// Yumuşak çizim: doku noktaları arasındaki renk geçişi hesaplanır, yakından bakınca kareler görünmez
#ifndef HD_KUCUK // Tactility'nin içindeki sürümde yer yok
#define YUMUSAK
#endif
static int hd_fine = 2; // 2: hepsi, 1: zemin ve gök hariç, 0: kapalı. Kutu yetişemezse azaltılır
void game_set_fine(int level) { hd_fine = level; }
int game_fine(void) { return hd_fine; }
#ifdef YUMUSAK
#define WIDE 0x07E0F81Fu // kırmızı, yeşil ve mavi arasında boşluk: üçü tek çarpmada karışır
#define BLEND(a, b, k) ((((a) * (32 - (uint32_t)(k)) + (b) * (uint32_t)(k)) >> 5) & WIDE)
static inline __attribute__((always_inline)) uint32_t wide(bool swapped, uint16_t c) { if (swapped) c = (uint16_t)(c << 8 | c >> 8); return (c | (uint32_t)c << 16) & WIDE; }
static inline __attribute__((always_inline)) uint16_t narrow(bool swapped, uint32_t x) { const uint16_t c = (uint16_t)(x | x >> 16); return swapped ? (uint16_t)(c << 8 | c >> 8) : c; }
/** Duvarın bir sütunu. t0, t1: yan yana iki doku sütunu, fu/32: ikincinin payı */
HOT static void hd_column(const Game* g, uint16_t* o, int n, const uint8_t* t0, const uint8_t* t1, int fu, int32_t v, int32_t step, int mask, const uint16_t* lut) {
    const bool sw = g->swapped; int last = -(1 << 20); uint32_t c0 = 0, c1 = 0;
#define TEXEL(i) BLEND(wide(sw, lut[t0[(i) & mask]]), wide(sw, lut[t1[(i) & mask]]), fu)
    for (v -= 32768; n-- > 0; o += SCR_W, v += step) {
        const int i = v >> 16;
        if (i != last) { c0 = i == last + 1 ? c1 : TEXEL(i); c1 = TEXEL(i + 1); last = i; }
        *o = narrow(sw, BLEND(c0, c1, v >> 11 & 31));
    }
#undef TEXEL
}
#endif
static uint32_t hash(uint32_t v) { v = (v ^ 61) ^ (v >> 16); v *= 9; v ^= v >> 4; v *= 0x27d4eb2d; return v ^ (v >> 15); }

/** Renk tabloları: çizerken çarpma yapılmasın diye her uzaklık için ayrı ton hazırlanır */
static void hd_shades(const Game* g, uint16_t* out, int palette, int dark, const int* fog) {
    const uint8_t* p = pixels(palette);
    for (int s = 0; s < FOG; s++) for (int i = 0; i < 256; i++) {
        int c[3], f = s * s * 58 / ((FOG - 1) * (FOG - 1));
        for (int k = 0; k < 3; k++) c[k] = p[i * 3 + k] * dark / 100;
        if (g->ash) { int grey = (c[0] * 3 + c[1] * 5 + c[2] * 2) / 10; c[0] = (c[0] + grey * 2) * 62 / 300; c[1] = (c[1] + grey * 2) * 52 / 300; c[2] = (c[2] + grey * 2) * 46 / 300; }
        for (int k = 0; k < 3; k++) c[k] = (c[k] * (100 - f) + fog[k] * f) / 100;
        out[s * 256 + i] = pack(g, c[0], c[1], c[2]);
    }
}

/** Harita değişince renkler, bina boyları ve zemin hazırlanır */
static void hd_load(Game* g) {
    int key = g->map_id * 2 + g->ash;
    if (hd.loaded == key) return;
    int sky = g->ash ? 3 : g->map_id, fog[3] = { 0, 0, 0 };
    const uint8_t *sp = pixels(R_P_GOK0 + sky * 2), *sd = pixels(R_GOK_0 + sky * 2);
    for (int i = 0; i < 256; i++) hd.sky[i] = pack(g, sp[i * 3], sp[i * 3 + 1], sp[i * 3 + 2]);
    int w = image(R_GOK_0)->w, h = image(R_GOK_0)->h, n = 0;
    for (int x = 0; x < w; x += 12, n++) { const uint8_t* c = sp + sd[(h - 3) * w + x] * 3; fog[0] += c[0]; fog[1] += c[1]; fog[2] += c[2]; }
    for (int k = 0; k < 3; k++) fog[k] /= n; // sis, ufkun ortalama rengi
    const int palette = R_P_HARITA0 + g->map_id * (R_P_HARITA1 - R_P_HARITA0);
    hd_shades(g, hd.wall[0], palette, 100, fog);
    hd_shades(g, hd.wall[FOG], palette, 66, fog);
    hd_shades(g, hd.sprite[0], R_P_RESIM, 100, fog);
    if (hd.loaded < 0 || hd.loaded / 2 != g->map_id) for (int i = 0; i < 2; i++) {
        const uint8_t* src = pixels(palette + (R_D0_CIM - R_P_HARITA0) + i);
        enum { BYTES = (DOKU * DOKU * 4 - 64) / 3 }; // yarı boylarıyla birlikte, en küçüğü 8x8
        if (!hd.floor_ram[i]) hd.floor_ram[i] = hd_alloc(BYTES);
        if (hd.floor_ram[i]) memcpy(hd.floor_ram[i], src, BYTES); // zemin RAM'den okunur, flaştan çok daha hızlı
        hd.floor[i] = hd.floor_ram[i] ? hd.floor_ram[i] : src;
    }
    hd.floor[G_CONCRETE] = hd.floor[G_ROAD];
    hd.roof = pixels(palette + (R_D0_SIGINAK - R_P_HARITA0))[DOKU / 2 * DOKU + DOKU * 70 / 128];
    // Yan yana bina kareleri tek bina sayılır: hepsi en küçük numarayı alır, boyu ve rengi o numara belirler
    uint16_t id[MAP_N * MAP_N];
    for (int i = 0; i < MAP_N * MAP_N; i++) {
        int x = i % MAP_N, y = i / MAP_N; char c = MAPS[g->map_id][y][x];
        bool edge = x == 0 || y == 0 || x == MAP_N - 1 || y == MAP_N - 1;
        id[i] = !edge && (c == '#' || c == 'W') ? (uint16_t)i : 0;
        hd.ground[i] = c == 'b' || c == 'D' ? G_CONCRETE : (x == MAP_MID - 1 || x == MAP_MID || y == MAP_MID - 1 || y == MAP_MID) ? G_ROAD : G_GROUND;
    }
    for (int pass = 0; pass < 12; pass++) for (int i = MAP_N; i < MAP_N * (MAP_N - 1); i++) if (id[i]) {
        const int near[4] = { i - 1, i + 1, i - MAP_N, i + MAP_N };
        for (int k = 0; k < 4; k++) if (id[near[k]] && id[near[k]] < id[i]) id[i] = id[near[k]];
    }
    for (int i = 0; i < MAP_N * MAP_N; i++) {
        uint32_t v = hash(id[i] + 7u);
        hd.height[i] = id[i] ? (uint8_t)(1 + v % (g->map_id == 1 ? 2 : 3)) : 0;
        hd.ruined[i] = id[i] && (g->ash || (g->map_id == 0 && (v >> 8) % 3 == 0));
        if (hd.ruined[i] && hd.height[i] < 2) hd.height[i] = 2;
        if (id[i]) hd.ruined[i] |= (uint8_t)((v >> 4 & 1) << 1); // ikinci bit: hangi cephe
    }
    hd.loaded = key;
}

static int fog_of(float d) { int s = (int)(d * FOG_STEP); return s > FOG - 1 ? FOG - 1 : s; }

HOT static void hd_add(Ray* r, int kind, int tex, float d, float top, float bottom, float low, int u, bool side) {
    if (r->count >= SEGS || bottom <= top) return;
    Segment* s = &r->s[r->count++];
    s->dist = TO_SEG(d); s->top = (int16_t)(clampf(top, -2000, 2000) * 8); s->bottom = (int16_t)clampf(bottom, -2000, 2000);
    s->kind = kind & 7; s->tex = tex & 31; s->u = (uint8_t)u; s->low = (uint8_t)(low * 200); s->shade = (uint8_t)(fog_of(d) + (side ? FOG : 0));
}

/** Bir sütunun ışını: önden arkaya bütün duvarlar. Alçak engelin üstünden arkası görünür. */
HOT static void hd_cast(Game* g, int x) {
    Ray* r = &hd.ray[x]; r->count = 0;
    const float cam = (x - SCR_W / 2) * (2.0f / SCR_W) * FOV, eye = hd.eye, hor = (float)g->horizon;
    const float rx = g->cam_cos - g->cam_sin * cam, ry = g->cam_sin + g->cam_cos * cam;
    int mx = (int)floorf(g->cam_x), my = (int)floorf(g->cam_y);
    const float ix = fabsf(rx) < 1e-5f ? 1e5f : fabsf(1 / rx), iy = fabsf(ry) < 1e-5f ? 1e5f : fabsf(1 / ry);
    const int stx = rx < 0 ? -1 : 1, sty = ry < 0 ? -1 : 1;
    float nx = (rx < 0 ? g->cam_x - mx : mx + 1 - g->cam_x) * ix, ny = (ry < 0 ? g->cam_y - my : my + 1 - g->cam_y) * iy;
    float d = 0.02f, limit = 1900; int side = 0;
    for (int step = 0; step < 60; step++) {
        const float next = MINF(nx, ny);
        const char ch = (mx < 0 || my < 0 || mx >= MAP_N || my >= MAP_N) ? 0 : g->map[my][mx];
        if (!ch) break;
        const float k = WALL_H / d, k2 = WALL_H / next;
        if (ch == 'b' || ch == 'D') {
            hd_add(r, SEG_CEILING, 0, next, hor - (BUNKER_H - eye) * k, hor - (BUNKER_H - eye) * k2, 0, 0, true);
            if (ch == 'D' && step > 0) {
                const float low = MINF(g->door, 0.84f); // yukarıdan inen kepenk ve kapının üst kirişi
                float w = side ? g->cam_x + d * rx : g->cam_y + d * ry;
                hd_add(r, SEG_DOOR, W_DOOR, d, hor - (BUNKER_H - eye) * k, hor + (eye - low) * k, low, (int)((w - floorf(w)) * 128), side);
            }
        } else if (ch != '.' && ch != '1' && ch != '2' && step > 0) {
            const int i = my * MAP_N + mx;
            float high = SAND_H, w = side ? g->cam_x + d * rx : g->cam_y + d * ry; const float uf = (w - floorf(w)) * 128; int tex = W_SAND, u = (int)uf & 127;
            if (ch == 'C') { high = CRATE_H; tex = W_CRATE; }
            else if (ch == 'K') { high = CONTAINER_H; tex = W_CONTAINER; }
            else if (ch == 'B') { high = BUNKER_H; tex = W_BUNKER; }
            else if (hd.height[i]) {
                high = hd.height[i]; tex = hd.ruined[i] & 2 ? W_B : W_A;
                if (tex == W_A && hash(i) % 4 == 0) u |= 128; // kapılı bölme
                if (hd.ruined[i] & 1) high -= (hash((uint32_t)(floorf(w * 8)) + (side ? 5000 : 0) + (side ? my : mx) * 77) & 7) * 0.13f; // yıkık tepe
            }
            const float top = hor + (eye - high) * k;
            if (top < limit) {
                hd_add(r, SEG_WALL, tex, d, top, MINF(limit, hor + eye * k + 1), uf - (int)uf, u, side); // duvarda low: u'nun kesri
                limit = top;
            }
            if (high < eye) {
                const float back = hor + (eye - high) * k2;
                if (back < limit) { hd_add(r, SEG_TOP, tex, next, back, limit, 0, 0, false); limit = back; }
            }
            if (limit < -40) break;
        }
        d = MAXF(next, 0.02f);
        if (nx < ny) { nx += ix; mx += stx; side = 0; } else { ny += iy; my += sty; side = 1; }
    }
}

static void (*hd_split)(void (*job)(void*, int, int), void* data, int count); // işi iki çekirdeğe böler (kutuda)
void game_set_split(void (*split)(void (*job)(void*, int, int), void*, int)) { hd_split = split; }
HOT static void hd_cast_some(void* data, int from, int to) { for (int x = from; x < to; x++) hd_cast((Game*)data, x); }

enum { VK_TREE = 110, VK_CAR = 114, VK_ME = 118 };

static void hd_prepare(Game* g, bool menu) {
    hd_load(g);
    Soldier* p = &g->s[g->me];
    // Kamera orijinaldeki gibi askerin arkasında; duvara gelince yaklaşır
    const float far = 1.125f, shoulder = 0.17f; // web: 3.6 m arkada, 0.55 m sağda (bir kare 3.2 m)
    float want = far;
    for (float t = 0.1f; t <= far && !menu; t += 0.1f) {
        const float r = shoulder * t / far;
        float x = p->x - g->cam_cos * t - g->cam_sin * r, y = p->y - g->cam_sin * t + g->cam_cos * r; bool stop = false;
        for (int i = 0; i < 4; i++) {
            char c = cell(g, (int)floorf(x + (i & 1 ? .16f : -.16f)), (int)floorf(y + (i & 2 ? .16f : -.16f)));
            stop |= solid(c) || (c == 'D' && g->door < 0.9f && !p->in_bunker);
        }
        if (stop) { want = t - 0.1f; break; }
    }
    hd.back = want < hd.back ? want : hd.back + (want - hd.back) * 0.25f;
    if (menu) hd.back = 0;
    const float part = hd.back / far;
    g->cam_x -= g->cam_cos * hd.back + g->cam_sin * shoulder * part; g->cam_y -= g->cam_sin * hd.back - g->cam_cos * shoulder * part;
    hd.eye = menu ? 0.86f : 0.53f + 0.205f * part + MAXF(-0.25f, g->eye - 0.5f);
    if (g->s[g->me].in_bunker) hd.eye = MINF(hd.eye, BUNKER_H - 0.08f);
    const float turn = g->cam_a < 0 ? g->cam_a + 2 * PI : g->cam_a;
    const int w = image(R_GOK_0)->w;
    if (hd_split) hd_split(hd_cast_some, g, SCR_W); else hd_cast_some(g, 0, SCR_W);
    static float bend[SCR_W]; // sütunların açısı hiç değişmez, bir kez hesaplanır
    if (bend[0] == 0) for (int x = 0; x < SCR_W; x++) bend[x] = atan2f((x - SCR_W / 2) * (2.0f / SCR_W) * FOV, 1);
    const float wide_sky = w * 32 / (2 * PI);
    for (int x = 0; x < SCR_W; x++) {
        int s = (int)((turn + bend[x]) * wide_sky); hd.horizon_x[x] = (uint16_t)((s + w * 64) % (w * 32));
    }
}

static void hd_add_things(Game* g, bool menu) { // sınırın ardındaki ağaçlar, araçlar ve oyuncunun kendisi
    if (!g->ash) for (int i = 0; i < MAP_N * 4; i++) {
        uint32_t v = hash(i * 31 + g->map_id * 977);
        int along = i % MAP_N, edge = i / MAP_N;
        if (along == MAP_MID - 1 || along == MAP_MID) continue; // yol açık kalır
        float out = 1.4f + (v >> 8 & 15) * 0.08f;
        float x = edge == 0 ? along + .5f : edge == 1 ? MAP_N - 1 + out : edge == 2 ? along + .5f : 1 - out;
        float y = edge == 0 ? 1 - out : edge == 1 ? along + .5f : edge == 2 ? MAP_N - 1 + out : along + .5f;
        if (v % 5 < 2) add_vis(g, x, y, 1.25f, 1.6f + (v >> 12 & 3) * .15f, 0, VK_TREE, g->map_id);
        else if (v % 23 == 5) add_vis(g, x, y, 2.0f, 1.0f, 0, VK_CAR, v >> 5 & 1);
    }
    if (!menu && hd.back > 0.6f && g->s[g->me].alive) add_vis(g, g->s[g->me].x, g->s[g->me].y, 0.516f, 0.7375f, g->s[g->me].z - 0.02f, VK_ME, g->me);
}

/** Nesnenin resmi; yoksa -1 (o zaman eski, hesapla çizilen görüntü kullanılır) */
static int hd_sprite(const Game* g, const Vis* v) {
    if (v->kind == VK_TREE) return R_AGAC_0 + v->id;
    if (v->kind == VK_CAR) return R_ARAC_0 + v->id;
    if (v->kind == VK_SOLDIER || v->kind == VK_ME) {
        const Soldier* s = &g->s[v->id];
        int pose = s->slide > 0 ? 4 : s->moving ? (int)(s->walk * 1.3f) & 3 : 0, t = team_of(v->id);
        if (v->kind == VK_ME) return R_BEN_0_0 + t * 5 + pose;
        float a = atan2f(s->y - g->cam_y, s->x - g->cam_x) + PI - s->angle;
        return R_ASKER_0_0_0 + t * 40 + pose * 8 + ((int)floorf(a * (4 / PI) + 0.5f) & 7);
    }
    const Fx* f = &g->fx[v->id];
    if (v->kind == FX_BOOM) return R_MANTAR_0 + (int)clampf(f->t / MAXF(f->life, .01f) * 8, 0, 7);
    if (v->kind == FX_CORPSE) return R_YERDE_0 + team_of(f->owner);
    return -1;
}

HOT static void hd_blit(const Band* b, int id, int x0, int y0, int w, int h, int shade) { // düz, engelsiz resim
    const Image* m = image(id); const uint8_t* px = assets + m->offset; const uint16_t* lut = hd.sprite[shade];
    int a = MAXF(y0, b->y0), e = MINF(y0 + h, b->y1);
    if (a >= e || w < 1 || h < 1) return;
    int32_t sv = ((int32_t)m->h << 16) / h;
    for (int x = MAXF(0, x0); x < MINF(SCR_W, x0 + w); x++) {
        const uint8_t* c = px + (x - x0) * m->w / w * m->h; int32_t v = (a - y0) * sv;
        uint16_t* o = b->out + (a - b->y0) * SCR_W + x;
        for (int y = a; y < e; y++, o += SCR_W, v += sv) { uint8_t q = c[v >> 16]; if (q) *o = lut[q]; }
    }
}

HOT static void hd_floor_row(const Band* b, int y, uint16_t* row) {
    const Game* g = b->g;
    const float dist = WALL_H * hd.eye / (y - g->horizon + 0.5f), k = dist * FOV * 2 / SCR_W;
    const float fx = g->cam_x + dist * (g->cam_cos + g->cam_sin * FOV), fy = g->cam_y + dist * (g->cam_sin - g->cam_cos * FOV);
    int32_t px = (int32_t)(clampf(fx, -400, 400) * 65536), py = (int32_t)(clampf(fy, -400, 400) * 65536);
    const int32_t sx = (int32_t)(-g->cam_sin * k * 65536), sy = (int32_t)(g->cam_cos * k * 65536);
    int level = 0, size = DOKU, skip = 0;
    for (float t = DOKU * MAXF(k, dist * dist / (WALL_H * hd.eye) * 0.4f); t > 1.3f && level < MIPS - 1; t *= 0.5f) { skip += size * size; size >>= 1; level++; }
    const uint8_t* tex[3] = { hd.floor[0] + skip, hd.floor[1] + skip, hd.floor[2] + skip };
    const int shift = 16 - DOKU_BIT + level, mask = size - 1, row_shift = DOKU_BIT - level;
    const int s = fog_of(dist);
    const uint16_t *lut = hd.wall[s], *dark = hd.wall[FOG + s];
    const uint16_t line = g->pal[C_WHITE][MINF(SHADES - 1, s)];
#ifdef YUMUSAK
    const bool fine = hd_fine > 1, sw = g->swapped; const int half = 1 << (shift - 1);
    int last = -1; uint32_t c00 = 0, c01 = 0, c10 = 0, c11 = 0;
#endif
#ifdef YUMUSAK
    uint32_t left = 0;
#endif
    for (int x = 0; x < SCR_W; x++, px += sx, py += sy) {
#ifdef YUMUSAK
        if (fine && x & 1 && x < SCR_W - 1) continue; // tek noktalar iki komşusunun ortalamasıdır
#endif
        const uint32_t cx = (uint32_t)px >> 16, cy = (uint32_t)py >> 16;
        int kind = G_GROUND;
        if (cx < MAP_N && cy < MAP_N) kind = hd.ground[cy * MAP_N + cx];
        else if (cx - (MAP_MID - 1) < 2 || cy - (MAP_MID - 1) < 2) kind = G_ROAD;
#ifdef YUMUSAK
        if (fine) {
            const int32_t qx = px - half, qy = py - half;
            const int tx = (qx >> shift) & mask, ty = (qy >> shift) & mask, now = kind << 20 | ty << 10 | tx;
            if (now != last) {
                const uint8_t *t = tex[kind], *t0 = t + (ty << row_shift), *t1 = t + (((ty + 1) & mask) << row_shift);
                const uint16_t* l = kind == G_CONCRETE ? dark : lut; const int next = (tx + 1) & mask;
                if (now == last + 1) { c00 = c01; c10 = c11; } else { c00 = wide(sw, l[t0[tx]]); c10 = wide(sw, l[t1[tx]]); }
                c01 = wide(sw, l[t0[next]]); c11 = wide(sw, l[t1[next]]);
                last = now;
            }
            const int fu = qx >> (shift - 5) & 31, fv = qy >> (shift - 5) & 31;
            uint32_t c = BLEND(BLEND(c00, c01, fu), BLEND(c10, c11, fu), fv);
            if (kind == G_ROAD && (((uint32_t)(px - (MAP_MID << 16) + 2100) < 4200 && (py & 0xFFFF) < 34000) || ((uint32_t)(py - (MAP_MID << 16) + 2100) < 4200 && (px & 0xFFFF) < 34000))) c = wide(sw, line);
            row[x] = narrow(sw, c);
            if (x > 1 && !(x & 1)) row[x - 1] = narrow(sw, BLEND(left, c, 16));
            left = c;
            continue;
        }
#endif
        const uint8_t c = tex[kind][(((py >> shift) & mask) << row_shift) | ((px >> shift) & mask)];
        if (kind == G_ROAD && (((uint32_t)(px - (MAP_MID << 16) + 2100) < 4200 && (py & 0xFFFF) < 34000) || ((uint32_t)(py - (MAP_MID << 16) + 2100) < 4200 && (px & 0xFFFF) < 34000))) row[x] = line;
        else row[x] = (kind == G_CONCRETE ? dark : lut)[c];
    }
}

/** Dikey duvar parçası; dokular sütun sütun saklandığı için flaş önbelleği iyi çalışır */
HOT static void hd_wall(const Band* b, int x, const Segment* s) {
    static const uint8_t TEX_OF[] = { R_D0_A_ALT, R_D0_B_ALT, R_D0_SIGINAK, R_D0_KAPI, R_D0_SANDIK, R_D0_KONTEYNER, R_D0_KUM };
    static const float REPEAT[] = { 1, 1, 1 / BUNKER_H, 1, 1 / 0.33f, 1 / CONTAINER_H, 1 / SAND_H };
    const Game* g = b->g; const int base = g->map_id * (R_P_HARITA1 - R_P_HARITA0);
    const int soft = TOP_Y(s) * 8 - s->top, edge = TOP_Y(s) - 1; // üst kenar noktasının duvarla kaplı payı
    const int a = MAXF(soft ? edge : edge + 1, b->y0), e = MINF(s->bottom, b->y1);
    if (a >= e) return;
    const float k = WALL_H / FROM_SEG(s->dist), rep = REPEAT[s->tex];
    int size = s->tex == W_CRATE ? DOKU / 2 : DOKU, skip = 0;
    while (size > 8 && size * rep > k * 1.5f) { skip += size * size; size >>= 1; }
    int u = s->u & 127; if (s->tex == W_CRATE) u = (u * 3) & 127;
#ifdef YUMUSAK
    const bool fine = hd_fine > 0;
    float uf = (s->u & 127) + (s->kind == SEG_WALL ? s->low * 0.005f : 0.5f);
    if (s->tex == W_CRATE) { uf *= 3; while (uf >= 128) uf -= 128; }
    uf = clampf(uf * size / 128 - 0.5f, 0, size - 1.01f);
    const int u0 = (int)uf, fu = (int)((uf - u0) * 32);
#endif
    u = u * size / 128;
    const uint16_t* lut = hd.wall[s->shade];
    uint16_t *o = b->out + (a - b->y0) * SCR_W + x, *const first = o;
    const uint16_t behind = *o;
    uint16_t* const foot = o + (e - 1 - a) * SCR_W; const uint16_t under = *foot; // duvarın zemine değdiği nokta
    // Yerden yükseklik: resimde aşağı doğru artan v
    const float ground = g->horizon + hd.eye * k;
    const float step = rep * size / k * 65536;
    const int fill = e == s->bottom && s->kind == SEG_WALL && (int)(ground + 1) == e ? (int)((ground + 1 - e) * 16) : 16;
    if (s->tex == W_A || s->tex == W_B) {
        int y = a;
        while (y < e) { // kat kat
            int floor_no = MAXF(0, (int)((ground - y - 0.5f) / k));
            int stop = MINF(e, (int)ceilf(ground - floor_no * k - 0.5f)); if (stop <= y) stop = y + 1;
            int id = floor_no ? (s->tex == W_A ? R_D0_A_UST : R_D0_B_UST) : s->tex == W_A && s->u & 128 ? R_D0_A_KAPI : TEX_OF[s->tex];
            const uint8_t* t = pixels(id + base) + skip + u * size;
            int32_t v = (int32_t)((k - (ground - floor_no * k - y - 0.5f)) * step);
#ifdef YUMUSAK
            if (fine) {
                t = pixels(id + base) + skip + u0 * size;
                hd_column(g, o, stop - y, t, t + size, fu, v, (int32_t)step, size - 1, lut);
                o += (stop - y) * SCR_W; y = stop; continue;
            }
#endif
            for (; y < stop; y++, o += SCR_W, v += (int32_t)step) *o = lut[t[(v >> 16) & (size - 1)]];
        }
        if (fill < 16) *foot = mix(g, under, *foot, fill);
        if (soft && a == edge) *first = mix(g, behind, *first, soft * 2);
        return;
    }
    const uint8_t* t = pixels(TEX_OF[s->tex] + base) + skip + u * size;
    // Kapının deseni alt kenarına bağlıdır: indikçe levhalar da iner
    const float bottom = s->kind == SEG_DOOR ? g->horizon + (hd.eye - s->low * 0.005f) * k : ground;
    int32_t v = (int32_t)clampf((a + 0.5f - bottom) * step, -2e9f, 2e9f);
#ifdef YUMUSAK
    if (fine) hd_column(g, o, e - a, t + (u0 - u) * size, t + (u0 - u + 1) * size, fu, v, (int32_t)step, size - 1, lut); else
#endif
    for (int y = a; y < e; y++, o += SCR_W, v += (int32_t)step) *o = lut[t[(v >> 16) & (size - 1)]];
    if (fill < 16) *foot = mix(g, under, *foot, fill);
    if (soft && a == edge) *first = mix(g, behind, *first, soft * 2);
}

HOT static void hd_top(const Band* b, int x, const Segment* s) { // sandık üstü ya da sığınak tavanı: düz renk
    static const uint8_t TOP_TEX[] = { R_D0_SIGINAK, R_D0_SIGINAK, R_D0_SIGINAK, R_D0_SIGINAK, R_D0_SANDIK, R_D0_KONTEYNER, R_D0_KUM };
    const int a = MAXF(TOP_Y(s), b->y0), e = MINF(s->bottom, b->y1);
    if (a >= e) return;
    uint16_t c;
    if (s->kind == SEG_CEILING) c = mix(b->g, hd.wall[s->shade][hd.roof], 0, 7);
    else c = mix(b->g, hd.wall[s->shade][pixels(TOP_TEX[s->tex] + b->g->map_id * (R_P_HARITA1 - R_P_HARITA0))[s->tex == W_CRATE ? DOKU * 5 / 32 * DOKU / 2 + DOKU / 16 : DOKU * 5 / 16 * DOKU + DOKU * 60 / 128]], b->g->pal[C_WHITE][0], 2);
    uint16_t* o = b->out + (a - b->y0) * SCR_W + x;
    for (int y = a; y < e; y++, o += SCR_W) *o = c;
}

HOT static void hd_world(const Band* b) {
    const Game* g = b->g;
    const uint8_t* sky = pixels(R_GOK_0 + (g->ash ? 3 : g->map_id) * 2);
    const int w = image(R_GOK_0)->w, h = image(R_GOK_0)->h;
    for (int y = b->y0; y < b->y1; y++) {
        uint16_t* row = b->out + (y - b->y0) * SCR_W;
        if (y >= g->horizon) { hd_floor_row(b, y, row); continue; }
        const int deep = MAXF(0, (h - 1) * 32 - (g->horizon - 1 - y) * 40 / GOK_BOL); // resim daha dar açıya göre çekildi, 1/32
        const uint8_t* s = sky + (deep >> 5) * w;
#ifdef YUMUSAK
        if (hd_fine > 1) {
            const uint8_t* s1 = deep >> 5 < h - 1 ? s + w : s; const int fv = deep & 31; const bool sw = g->swapped;
            int last = -2; uint32_t c0 = 0, c1 = 0;
            for (int x = 0; x < SCR_W; x++) {
                const int i = hd.horizon_x[x] >> 5;
                if (i != last) {
                    const int j = i + 1 < w ? i + 1 : 0;
                    c0 = i == last + 1 ? c1 : BLEND(wide(sw, hd.sky[s[i]]), wide(sw, hd.sky[s1[i]]), fv);
                    c1 = BLEND(wide(sw, hd.sky[s[j]]), wide(sw, hd.sky[s1[j]]), fv); last = i;
                }
                row[x] = narrow(sw, BLEND(c0, c1, hd.horizon_x[x] & 31));
            }
            continue;
        }
#endif
        for (int x = 0; x < SCR_W; x++) row[x] = hd.sky[s[hd.horizon_x[x] >> 5]];
    }
    for (int i = 0; i < MAX_FX; i++) if (g->fx[i].kind == FX_MUSHROOM) { // gökte büyüyen mantar bulutu
        float t = g->fx[i].t, r = MINF(1, t / 2.5f); int s = (int)(60 + 110 * r);
        hd_blit(b, R_MANTAR_0 + (int)MINF(7, t * 2.2f), 160 - s * 2 / 5, g->horizon + 4 - s, s * 4 / 5, s, 0);
    }
    for (int x = 0; x < SCR_W; x++) for (int i = hd.ray[x].count - 1; i >= 0; i--) {
        const Segment* s = &hd.ray[x].s[i];
        if (s->kind == SEG_TOP || s->kind == SEG_CEILING) hd_top(b, x, s); else hd_wall(b, x, s);
    }
    for (int i = 0; i < g->vis_count; i++) { // uzaktan yakına
        const Vis* v = &g->vis[i];
        const int x0 = v->cx - v->w / 2, a = MAXF(v->top, b->y0), e = MINF(v->top + v->h, b->y1);
        if (a >= e) continue;
        const int id = hd_sprite(g, v), shade = v->kind == FX_BOOM ? 0 : fog_of(v->dist);
        const Image* m = id < 0 ? NULL : image(id); const uint16_t* lut = hd.sprite[shade];
        const int32_t sv = m ? ((int32_t)m->h << 16) / v->h : 0;
        for (int x = MAXF(0, x0); x < MINF(SCR_W, x0 + v->w); x++) {
            int from = a, to = e; const Ray* r = &hd.ray[x];
            for (int k = 0; k < r->count; k++) if (FROM_SEG(r->s[k].dist) < v->dist) { // önündeki duvarlar örter
                if (r->s[k].kind == SEG_DOOR) from = MAXF(from, r->s[k].bottom); else to = MINF(to, TOP_Y(&r->s[k]));
            }
            if (from >= to) continue;
            uint16_t* o = b->out + (from - b->y0) * SCR_W + x;
#ifdef YUMUSAK
            if (m && hd_fine > 0 && (v->kind != FX_BOOM || v->h < 100)) { // dört nokta karışır; boş noktanın yerine arkadaki renk geçer
                const bool sw = g->swapped; const uint8_t* px = assets + m->offset;
                const float ru = (float)m->w / v->w, rv = (float)m->h / v->h, mu = (x - x0 + 0.5f) * ru, gap = MAXF(1, MINF(2, ru * 0.5f));
                const float uf = mu - gap * 0.5f; const int ua = (int)floorf(uf), fu = ru > 2 ? 16 : (int)((uf - ua) * 32);
                const uint8_t *ca = px + (int)clampf(ua, 0, m->w - 1) * m->h, *cb = px + (int)clampf(ua + (int)gap, 0, m->w - 1) * m->h;
                const int down = rv > 2 ? (int)(rv * 0.5f) : 1, end = m->h - 1;
                int32_t q = (int32_t)(((from - v->top + 0.5f) * rv - down * 0.5f) * 65536); const int32_t add = (int32_t)(rv * 65536);
                for (int y = from; y < to; y++, o += SCR_W, q += add) {
                    int i = q >> 16, j = i + down; if (i < 0) i = 0; if (i > end) i = end; if (j > end) j = end;
                    const uint8_t a0 = ca[i], a1 = ca[j], b0 = cb[i], b1 = cb[j];
                    if (!(a0 | a1 | b0 | b1)) continue;
                    const uint32_t back = a0 && a1 && b0 && b1 ? 0 : wide(sw, *o); const int fv = down > 1 ? 16 : q >> 11 & 31;
                    const uint32_t l = BLEND(a0 ? wide(sw, lut[a0]) : back, a1 ? wide(sw, lut[a1]) : back, fv), r2 = BLEND(b0 ? wide(sw, lut[b0]) : back, b1 ? wide(sw, lut[b1]) : back, fv);
                    *o = narrow(sw, BLEND(l, r2, fu));
                }
                continue;
            }
#endif
            if (m) {
                const uint8_t* c = assets + m->offset + (x - x0) * m->w / v->w * m->h; int32_t q = (from - v->top) * sv;
                const int before = x > x0 ? (x - x0 - 1) * m->w / v->w * m->h : 0, after = x < x0 + v->w - 1 ? (x - x0 + 1) * m->w / v->w * m->h : 0;
                if (v->h < 50) { for (int y = from; y < to; y++, o += SCR_W, q += sv) { uint8_t t = c[q >> 16]; if (t) *o = lut[t]; } continue; }
                const uint8_t *l = assets + m->offset + before, *n = assets + m->offset + after; uint8_t up = 1;
                for (int y = from; y < to; y++, o += SCR_W, q += sv) { // yakındaki resmin dış kenarı arkasıyla karışır, tırtık görünmez
                    const int i = q >> 16; const uint8_t t = c[i];
                    if (t) *o = !up || !l[i] || !n[i] ? mix(g, *o, lut[t], 9) : lut[t];
                    up = t;
                }
            } else {
                int u = (x - x0) * 256 / v->w;
                for (int y = from; y < to; y++, o += SCR_W) { int c = sprite_color(g, v, u, (y - v->top) * 255 / v->h); if (c) *o = g->pal[c][MINF(SHADES - 1, shade)]; }
            }
        }
        if (v->kind == FX_PLANE_BOMB) hd_blit(b, R_BOMBA, v->cx - v->h / 6, v->top + v->h * 5 / 9, v->h / 3, v->h * 4 / 9, shade);
        if ((v->kind == VK_SOLDIER || v->kind == VK_ME) && g->s[v->id].muzzle > 0 && hd.ray[(int)clampf(v->cx, 0, SCR_W - 1)].count) {
            int cx = v->cx + (v->kind == VK_ME ? v->w / 5 : 0), cy = v->top + v->h * 2 / 5, z = MAXF(2, v->h / 14);
            if (v->kind == VK_ME) { circle(b, cx, cy, z, C_ORANGE, true); circle(b, cx, cy, z / 2, C_FIRE, true); }
        }
    }
}

// ---- Yazı ve arayüz: orijinal oyunun yazı tipi, yuvarlak düğmeler ----
typedef struct { uint16_t code; uint8_t w, advance; uint32_t offset; } HdGlyph;
static const HdGlyph* hd_glyph(int size, int code) {
    const uint8_t* t = pixels(R_YAZI_1 + size - 1); int n = t[0] | t[1] << 8;
    const HdGlyph* g = (const HdGlyph*)(const void*)(t + 4);
    for (int i = 0; i < n; i++) if (g[i].code == code) return &g[i];
    return NULL;
}
static int hd_text_w(const char* s, int size) { int w = 0; while (*s) { const HdGlyph* c = hd_glyph(size, next_char(&s)); if (c) w += c->advance; } return w; }
static void hd_text(const Band* b, int x, int y, const char* s, int size, int color) {
    const uint8_t* t = pixels(R_YAZI_1 + size - 1); const int n = t[0] | t[1] << 8, h = t[2], up = t[3];
    const uint8_t* data = t + 4 + n * 8; const uint16_t c = b->g->pal[color][0];
    y -= up; x -= size < 3 ? 2 : 3;
    if (y >= b->y1 || y + h <= b->y0) return;
    const int a = MAXF(y, b->y0), e = MINF(y + h, b->y1);
    while (*s) {
        const HdGlyph* gl = hd_glyph(size, next_char(&s));
        if (!gl) continue;
        for (int i = 0; i < gl->w; i++) if (x + i >= 0 && x + i < SCR_W) {
            int k = i * h + a - y; uint16_t* o = b->out + (a - b->y0) * SCR_W + x + i;
            for (int yy = a; yy < e; yy++, o += SCR_W, k++) {
                int v = data[gl->offset + (k >> 1)] >> (k & 1 ? 4 : 0) & 15;
                if (v == 15) *o = c; else if (v > 3) *o = mix(b->g, 0, c, (v - 4) * 16 / 11); else if (v) *o = mix(b->g, *o, 0, v * 5);
            }
        }
        x += gl->advance;
    }
}
static void hd_panel(const Band* b, int x, int y, int w, int h, int color, int edge) { // köşesi yuvarlak, üstü açık renk
    const uint16_t c = b->g->pal[color][0], line = b->g->pal[edge][0], white = b->g->pal[C_WHITE][0];
    static const uint8_t CUT[4] = { 4, 2, 1, 1 };
    for (int yy = MAXF(y, b->y0); yy < MINF(y + h, b->y1); yy++) {
        int r = yy - y, q = y + h - 1 - yy, near = MINF(r, q), cut = near < 4 ? CUT[near] : 0;
        uint16_t f = mix(b->g, c, r < h / 2 ? white : 0, r < h / 2 ? 3 - r * 4 / h : 1);
        for (int xx = MAXF(0, x + cut); xx < MINF(SCR_W, x + w - cut); xx++) {
            int side = MINF(xx - x - cut, x + w - cut - 1 - xx);
            b->out[(yy - b->y0) * SCR_W + xx] = near < 2 || side < 2 ? line : f;
        }
    }
}
HOT static void hd_ring(const Band* b, int cx, int cy, int r) { // yarı saydam çubuk
    const uint16_t white = b->g->pal[C_WHITE][0];
    for (int y = MAXF(cy - r, b->y0); y <= cy + r && y < b->y1; y++) for (int x = MAXF(cx - r, 0); x <= cx + r && x < SCR_W; x++) {
        int d = (x - cx) * (x - cx) + (y - cy) * (y - cy);
        if (d <= r * r) { uint16_t* o = &b->out[(y - b->y0) * SCR_W + x]; *o = mix(b->g, *o, white, d >= (r - 2) * (r - 2) ? 11 : r < 20 ? 8 : 2); }
    }
}
/** Web'deki gibi yuvarlak düğme: içi yarı saydam, kenarı renkli ve yumuşak */
HOT static void hd_button(const Band* b, int cx, int cy, int r, int edge, int fill, int k) {
    const uint16_t line = b->g->pal[edge][0], in = b->g->pal[fill][0];
    for (int y = MAXF(cy - r - 1, b->y0); y <= cy + r + 1 && y < b->y1; y++) for (int x = MAXF(cx - r - 1, 0); x <= cx + r + 1 && x < SCR_W; x++) {
        const int d = (x - cx) * (x - cx) + (y - cy) * (y - cy);
        uint16_t* o = &b->out[(y - b->y0) * SCR_W + x];
        if (d <= (r - 3) * (r - 3)) { *o = mix(b->g, *o, in, k); continue; }
        if (d > (r + 1) * (r + 1)) continue;
        const float q = sqrtf((float)d), ring = clampf(1.5f - fabsf(q - (r - 1)), 0, 1); // 2 noktalık halka
        if (q < r - 1) *o = mix(b->g, *o, in, k);
        *o = mix(b->g, *o, line, (int)(ring * 16));
    }
}
static void hd_aim(const Band* b, int cx, int cy) { // ortada nokta, çevresinde ince halka
    const uint16_t white = b->g->pal[C_WHITE][0];
    for (int y = MAXF(cy - 7, b->y0); y <= cy + 7 && y < b->y1; y++) for (int x = cx - 7; x <= cx + 7; x++) {
        const float q = sqrtf((float)((x - cx) * (x - cx) + (y - cy) * (y - cy)));
        const float k = MAXF(clampf(1.9f - q, 0, 1), clampf(1.2f - fabsf(q - 5.5f), 0, 1) * 0.75f);
        uint16_t* o = &b->out[(y - b->y0) * SCR_W + x];
        if (k > 0) *o = mix(b->g, *o, white, (int)(k * 16));
    }
}
static void hd_menu_back(const Band* b) {
    const uint8_t *p = pixels(R_P_KAPAK), *d = pixels(R_KAPAK); const int w = image(R_KAPAK)->w, h = image(R_KAPAK)->h;
    uint16_t* o = b->out;
    for (int y = b->y0; y < b->y1; y++) for (int x = 0; x < SCR_W; x++) { const uint8_t* c = p + d[y * h / SCR_H * w + x * w / SCR_W] * 3; *o++ = pack(b->g, c[0], c[1], c[2]); }
    hd_blit(b, R_LOGO, 160 - image(R_LOGO)->w / 2, 0, image(R_LOGO)->w, image(R_LOGO)->h, 0);
}
/** Dokunma ayarı ekranı: sırayla üç hedef gösterilir */
void game_render_calibration(Game* g, uint16_t* out, int y0, int y1, int step) {
    Band b = { g, out, y0, y1 };
    hd_menu_back(&b); dim(&b, 0, 86, 320, 154);
    hd_text(&b, 160 - hd_text_w("HEDEFİN ORTASINA DOKUN", 2) / 2, 112, "HEDEFİN ORTASINA DOKUN", 2, C_WHITE);
    const int x = CALIBRATION[step][0], y = CALIBRATION[step][1];
    circle(&b, x, y, 16, C_RED, true); circle(&b, x, y, 11, C_WHITE, true); circle(&b, x, y, 6, C_RED, true); circle(&b, x, y, 1, C_WHITE, true);
}
static void hd_minimap(const Band* b) {
    const Game* g = b->g; enum { X = 4, Y = 4 };
    for (int y = MAXF(Y, b->y0); y < MINF(Y + MAP_N * 2, b->y1); y++) for (int x = 0; x < MAP_N * 2; x++) {
        const int i = (y - Y) / 2 * MAP_N + x / 2; const char c = g->map[(y - Y) / 2][x / 2]; uint16_t* o = b->out + (y - b->y0) * SCR_W + X + x;
        *o = hd.height[i] ? g->pal[C_CONC][0] : c == 'B' || c == 'b' || c == 'D' ? g->pal[C_YELLOW][0] : c == 'C' ? g->pal[C_CRATE][0] : c == 'K' ? g->pal[C_STEEL][0]
            : hd.ground[i] == G_ROAD ? g->pal[C_GREY][0] : mix(g, g->pal[C_GREEN_D][0], g->pal[C_GREY][0], 9);
    }
    frame(b, X - 2, Y - 2, MAP_N * 2 + 4, MAP_N * 2 + 4, C_BLACK);
    for (int i = 0; i < SOLDIERS; i++) if (g->s[i].alive && team_of(i) == team_of(g->me))
        circle(b, X + (int)(g->s[i].x * 2), Y + (int)(g->s[i].y * 2), is_human(g, i) ? 2 : 1, i == g->me ? C_WHITE : is_human(g, i) ? C_YELLOW : team_of(i) ? C_RED : C_BLUE, true);
}
