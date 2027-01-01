// Yalnız oyun sürümünün Wi-Fi ekranı: ağ listesi ve şifre klavyesi. Ağa bağlanma işi firmware/main/main.cpp'dedir.
#pragma once
#include "ascii.h"

static int ascii_w(const char* s) { int w = 0; for (; *s; s++) w += *s >= 32 && *s < 127 ? ASCII_W[*s - 32] : 8; return w; }
static void ascii_text(const Band* b, int x, int y, const char* s, int color) {
    const uint16_t c = b->g->pal[color][0];
    for (; *s && x < SCR_W; s++) {
        const int i = *s >= 32 && *s < 127 ? *s - 32 : '?' - 32;
        for (int yy = MAXF(y, b->y0); yy < MINF(y + ASCII_H, b->y1); yy++)
            for (int k = 0; k < 16; k++) if (ASCII_FONT[i][yy - y] << k & 0x8000 && x + k >= 0 && x + k < SCR_W) b->out[(yy - b->y0) * SCR_W + x + k] = c;
        x += ASCII_W[i];
        if (*s & 0x80) while ((s[1] & 0xC0) == 0x80) s++; // UTF-8 harf tek '?' olur
    }
}

static const char* const KEYS[3][4] = {
    { "1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm" },
    { "1234567890", "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM" },
    { "!@#$%^&*()", "-_=+[]{}|\\", ";:'\",.<>", "/?`~" } };
typedef struct { int16_t x, y, w, h; } Box;
static bool inside(Box r, int x, int y) { return x >= r.x && y >= r.y && x < r.x + r.w && y < r.y + r.h; }
static Box key_box(const char* row, int r, int i) { const int n = (int)strlen(row); return (Box){ (int16_t)(160 - n * 16 + i * 32), (int16_t)(58 + r * 35), 31, 34 }; }
static const Box LIST_FORGET = { 226, 2, 90, 28 }, LIST_BACK = { 6, 202, 98, 34 }, LIST_SCAN = { 110, 202, 98, 34 }, LIST_NEXT = { 214, 202, 100, 34 },
    PASS_BACK = { 2, 202, 62, 36 }, PASS_CASE = { 66, 202, 62, 36 }, PASS_SPACE = { 130, 202, 50, 36 }, PASS_DEL = { 182, 202, 50, 36 }, PASS_OK = { 234, 202, 84, 36 };
static Box row_box(int i) { return (Box){ 6, (int16_t)(34 + i * 33), 308, 31 }; }

bool wifi_same(const char* saved, const char* found) {
    const size_t n = strlen(saved);
    return n && !strncmp(saved, found, n) && (!found[n] || strstr(found + n, "2.4") || strstr(found + n, "2,4"));
}
static bool any_saved(const WifiScreen* u) { for (int i = 0; i < u->saved_count; i++) if (*u->saved[i].ssid) return true; return false; }
int wifi_screen_touch(WifiScreen* u, bool down, int x, int y) {
    if (down) { u->down = true; u->x = (int16_t)x; u->y = (int16_t)y; return WIFI_NOTHING; } // kaydırarak düzeltilebilsin: parmak kalkınca basılır
    if (!u->down) return WIFI_NOTHING;
    u->down = false; x = u->x; y = u->y;
    if (u->busy) return WIFI_NOTHING;
    if (!u->typing) {
        if (any_saved(u) && inside(LIST_FORGET, x, y)) return WIFI_FORGET_ALL;
        if (inside(LIST_BACK, x, y)) return WIFI_SKIP;
        if (inside(LIST_SCAN, x, y)) return WIFI_SCAN;
        if (inside(LIST_NEXT, x, y)) { u->page = (u->page + 1) * WIFI_ROWS < u->count ? u->page + 1 : 0; return WIFI_NOTHING; }
        for (int i = 0; i < WIFI_ROWS; i++) {
            const int k = u->page * WIFI_ROWS + i;
            if (k >= u->count || !inside(row_box(i), x, y)) continue;
            strcpy(u->ssid, u->nets[k].ssid); u->password[0] = 0; u->kept = false; u->message = "";
            if (!u->nets[k].locked) return WIFI_CONNECT;
            for (int j = 0; j < u->saved_count; j++) if (wifi_same(u->saved[j].ssid, u->ssid)) { strcpy(u->password, u->saved[j].password); u->kept = true; u->message = "YENİ ŞİFRE İÇİN SİL'E BAS"; break; }
            u->typing = true; u->keys = 0;
        }
        return WIFI_NOTHING;
    }
    const int n = (int)strlen(u->password); char c = 0;
    if (inside(PASS_BACK, x, y)) { u->typing = false; u->message = ""; return WIFI_NOTHING; }
    if (inside(PASS_CASE, x, y)) { u->keys = (u->keys + 1) % 3; return WIFI_NOTHING; }
    if (inside(PASS_DEL, x, y) && u->kept) { u->kept = false; u->password[0] = 0; u->message = "ŞİFRE SİLİNDİ"; return WIFI_FORGET; }
    if (inside(PASS_DEL, x, y)) { if (n) u->password[n - 1] = 0; return WIFI_NOTHING; }
    if (inside(PASS_OK, x, y)) { if (n >= 8) return WIFI_CONNECT; u->message = "ŞİFRE EN AZ 8 HARF"; return WIFI_NOTHING; }
    if (inside(PASS_SPACE, x, y)) c = ' ';
    for (int r = 0; r < 4; r++) for (int i = 0; KEYS[u->keys][r][i]; i++) if (inside(key_box(KEYS[u->keys][r], r, i), x, y)) c = KEYS[u->keys][r][i];
    if (c && u->kept) { u->kept = false; u->password[0] = c; u->password[1] = 0; u->message = ""; }
    else if (c && n < 63) { u->password[n] = c; u->password[n + 1] = 0; u->message = ""; }
    return WIFI_NOTHING;
}

static void wifi_key(const Band* b, const WifiScreen* u, Box r, const char* s, bool ascii, int color) {
    const bool on = u->down && inside(r, u->x, u->y);
    rect(b, r.x, r.y, r.w, r.h, on ? C_YELLOW : color);
    if (ascii) ascii_text(b, r.x + (r.w - ascii_w(s)) / 2, r.y + 7, s, on ? C_BLACK : C_WHITE);
    else text_c(b, r.x + r.w / 2, r.y + r.h / 2 - 4, s, 1, on ? C_BLACK : C_WHITE);
}

void game_render_wifi(Game* g, uint16_t* out, int y0, int y1, const WifiScreen* u) {
    Band band = { g, out, y0, y1 }; const Band* b = &band;
    rect(b, 0, 0, SCR_W, SCR_H, C_BLACK);
    if (!u->typing) {
        const bool forget = any_saved(u) && !u->busy;
        text_c(b, forget ? 112 : 160, 8, u->busy ? u->message : "WI-FI AĞINI SEÇ", 2, C_YELLOW);
        if (forget) wifi_key(b, u, LIST_FORGET, "ŞİFRELERİ SİL", false, C_RED_D);
        for (int i = 0; i < WIFI_ROWS; i++) {
            const int k = u->page * WIFI_ROWS + i; if (k >= u->count) break;
            const Box r = row_box(i); const bool on = u->down && inside(r, u->x, u->y);
            rect(b, r.x, r.y, r.w, r.h, on ? C_BLUE : C_PANEL); const char* name = u->nets[k].ssid; const int len = (int)strlen(name);
            if (ascii_w(name) < 224) ascii_text(b, r.x + 10, r.y + 6, name, C_WHITE);
            else { // uzun adın sonu da görünsün: "_2.4GHz" ve "_5GHz" orada ayrılır
                const char* tail = name + (len > 8 ? len - 8 : 0); const int tx = 232 - ascii_w(tail);
                ascii_text(b, r.x + 10, r.y + 6, name, C_WHITE); rect(b, tx - 20, r.y, 320 - tx, r.h, on ? C_BLUE : C_PANEL);
                ascii_text(b, tx - 16, r.y + 6, "..", C_CONC); ascii_text(b, tx, r.y + 6, tail, C_WHITE);
            }
            rect(b, 236, r.y, 78, r.h, on ? C_BLUE : C_PANEL); // uzun ad çubuklara taşmasın
            if (u->nets[k].locked) text(b, 242, r.y + 12, "ŞİFRELİ", 1, C_CONC);
            const int bars = u->nets[k].rssi > -55 ? 4 : u->nets[k].rssi > -67 ? 3 : u->nets[k].rssi > -78 ? 2 : 1;
            for (int j = 0; j < 4; j++) rect(b, 288 + j * 6, r.y + 22 - j * 4, 4, 4 + j * 4, j < bars ? C_GREEN : C_GREY);
        }
        if (!u->count && !u->busy) text_c(b, 160, 100, "AĞ BULUNAMADI, YENİDEN TARA", 1, C_WHITE);
        if (!u->busy && *u->message) { rect(b, 0, 180, 320, 20, C_RED_D); text_c(b, 160, 186, u->message, 1, C_WHITE); }
        wifi_key(b, u, LIST_BACK, "WI-FI'SİZ", false, C_RED_D); wifi_key(b, u, LIST_SCAN, "YENİDEN TARA", false, C_BLUE_D); wifi_key(b, u, LIST_NEXT, "DİĞERLERİ", false, C_BLUE_D);
        return;
    }
    ascii_text(b, 6, 3, u->ssid, C_YELLOW);
    if (*u->message) { rect(b, 170, 0, 150, 22, C_BLACK); text_c(b, 244, 8, u->message, 1, u->busy ? C_GREEN : C_RED); }
    rect(b, 2, 25, 316, 28, C_PANEL); frame(b, 2, 25, 316, 28, C_YELLOW);
    const char* shown = u->kept ? "************" : u->password;
    const int w = ascii_w(shown), x = w > 296 ? 304 - w : 8; // uzun şifrenin sonu görünür
    ascii_text(b, x, 29, *u->password ? shown : "sifre", *u->password ? C_WHITE : C_CONC2);
    if (*u->password) rect(b, x + w + 1, 30, 2, 18, C_YELLOW);
    char t[2] = { 0, 0 };
    for (int r = 0; r < 4; r++) for (int i = 0; KEYS[u->keys][r][i]; i++) { t[0] = KEYS[u->keys][r][i]; wifi_key(b, u, key_box(KEYS[u->keys][r], r, i), t, true, C_PANEL); }
    static const char* const NEXT[3] = { "ABC", "#+=", "abc" };
    wifi_key(b, u, PASS_BACK, "GERİ", false, C_RED_D); wifi_key(b, u, PASS_CASE, NEXT[u->keys], true, C_BLUE_D); wifi_key(b, u, PASS_SPACE, "BOŞLUK", false, C_PANEL);
    wifi_key(b, u, PASS_DEL, "SİL", false, C_BLUE_D); wifi_key(b, u, PASS_OK, "BAĞLAN", false, C_GREEN_D);
}
