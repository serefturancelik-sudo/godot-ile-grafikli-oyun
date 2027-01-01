// Oyunu bilgisayarda, ekransız oynatıp denetler ve kareleri PPM olarak yazar.
// Derleme: gcc -O2 -fsanitize=address,undefined -I../main/Source oyna.c -lm -o oyna && ./oyna <klasör>
#ifdef HD_KUCUK
#define VERI "../tactility/veri.bin"
#else
#define VERI "../firmware/veri.bin"
#endif
#include "../main/Source/game.c"
#include <stdio.h>
#include <time.h>
static int fails;
static void check(bool ok, const char* name) { printf("%s %s\n", ok ? "GECTI" : "KALDI", name); fails += !ok; }
static uint16_t fb[SCR_W * SCR_H];
static void shot(Game* g, const char* dir, const char* name) {
    game_prepare(g);
    for (int y = 0; y < SCR_H; y += 20) game_render(g, fb + y * SCR_W, y, y + 20);
    char p[300]; snprintf(p, sizeof p, "%s/%s.ppm", dir, name);
    FILE* f = fopen(p, "wb"); fprintf(f, "P6 320 240 255\n");
    for (int i = 0; i < SCR_W * SCR_H; i++) { int c = fb[i]; fputc((c >> 11) * 255 / 31, f); fputc(((c >> 5) & 63) * 255 / 63, f); fputc((c & 31) * 255 / 31, f); }
    fclose(f);
}
static void tap(Game* g, int x, int y) { game_update(g, .03f, false, 0, 0); game_update(g, .03f, true, x, y); game_update(g, .03f, false, 0, 0); }
static Game* begin(int map, int level) { SaveData s = {0}; Game* g = game_create(&s, 77 + map, false); g->map_id = map; g->level = level; tap(g, 100, 95); return g; }
#if defined(HD) && !defined(HD_KUCUK)
static void wshot(Game* g, WifiScreen* u, const char* dir, const char* name) {
    for (int y = 0; y < SCR_H; y += 20) game_render_wifi(g, fb + y * SCR_W, y, y + 20, u);
    char p[300]; snprintf(p, sizeof p, "%s/%s.ppm", dir, name);
    FILE* f = fopen(p, "wb"); fprintf(f, "P6 320 240 255\n");
    for (int i = 0; i < SCR_W * SCR_H; i++) { int c = fb[i]; fputc((c >> 11) * 255 / 31, f); fputc(((c >> 5) & 63) * 255 / 63, f); fputc((c & 31) * 255 / 31, f); }
    fclose(f);
}
static int wtap(WifiScreen* u, Box r) { wifi_screen_touch(u, true, r.x + r.w / 2, r.y + r.h / 2); return wifi_screen_touch(u, false, 0, 0); }
static int type_text(WifiScreen* u, const char* s) { // her harfi bulup düğmesine basar
    int missing = 0;
    for (; *s; s++) {
        if (*s == ' ') { wtap(u, PASS_SPACE); continue; }
        bool found = false;
        for (int k = 0; k < 3 && !found; k++) for (int r = 0; r < 4 && !found; r++) { const char* q = strchr(KEYS[k][r], *s); if (q) { while (u->keys != k) wtap(u, PASS_CASE); wtap(u, key_box(KEYS[k][r], r, (int)(q - KEYS[k][r]))); found = true; } }
        missing += !found;
    }
    return missing;
}
static void wifi_test(const char* d) {
    SaveData s = {0}; Game* g = game_create(&s, 5, false); WifiScreen u = {0}; u.message = "";
    const char* names[7] = { "Superonline_WiFi_5G", "TurkTelekom_T4K2A", "Cok Uzun Isimli Bir Kablosuz Ag 1", "Misafir", "Çağrı Evi", "Komsu", "FiberEv_TP00A0_2.4GHz" };
    for (int i = 0; i < 7; i++) { strncpy(u.nets[i].ssid, names[i], 32); u.nets[i].rssi = (int8_t)(-45 - i * 8); u.nets[i].locked = i != 3; } u.count = 7;
    wshot(g, &u, d, "w_liste");
    check(wtap(&u, LIST_SCAN) == WIFI_SCAN && wtap(&u, LIST_BACK) == WIFI_SKIP, "Wi-Fi: tara ve gec dugmeleri");
    wtap(&u, LIST_NEXT); wshot(g, &u, d, "w_liste2"); check(u.page == 1, "Wi-Fi: diger aglar"); wtap(&u, LIST_NEXT); check(u.page == 0, "Wi-Fi: basa doner");
    check(wtap(&u, row_box(3)) == WIFI_CONNECT && !strcmp(u.ssid, "Misafir") && !u.typing, "Wi-Fi: sifresiz ag dogrudan baglanir");
    wtap(&u, row_box(1)); check(u.typing && !strcmp(u.ssid, names[1]), "Wi-Fi: sifre ekrani");
    WifiSaved saved[2] = { { "Baska", "x" }, { "", "eskisifre" } }; strcpy(saved[1].ssid, u.nets[2].ssid); u.typing = false;
    check(wtap(&u, LIST_FORGET) == WIFI_NOTHING, "Wi-Fi: kayit yokken silme dugmesi yok"); u.saved = saved; u.saved_count = 2;
    wshot(g, &u, d, "w_liste_sil"); check(wtap(&u, LIST_FORGET) == WIFI_FORGET_ALL, "Wi-Fi: sifreleri sil dugmesi");
    check(wtap(&u, row_box(2)) == WIFI_NOTHING && u.typing && u.kept && wtap(&u, PASS_OK) == WIFI_CONNECT && !strcmp(u.password, "eskisifre"), "Wi-Fi: kayitli agin sifresi hazir");
    wshot(g, &u, d, "w_kayitli"); check(wtap(&u, PASS_DEL) == WIFI_FORGET && !*u.password && !u.kept, "Wi-Fi: SIL kaydi siler"); wtap(&u, PASS_BACK);
    wtap(&u, row_box(2)); type_text(&u, "y"); check(!u.kept && !strcmp(u.password, "y"), "Wi-Fi: yazinca yeni sifre baslar"); u.typing = false;
    check(wifi_same("Ev", "Ev") && wifi_same("Ev", "Ev_2.4GHz") && !wifi_same("Ev", "Ev_5GHz") && !wifi_same("Ev", "Evren") && !wifi_same("", "Ev") && !wifi_same("Ev_2.4GHz", "Ev"), "Wi-Fi: 2.4GHz ekli ad taninir");
    wtap(&u, row_box(1)); check(u.typing && !*u.password, "Wi-Fi: baska agda sifre bos");
    type_text(&u, "kisa"); check(wtap(&u, PASS_OK) == WIFI_NOTHING && *u.message, "Wi-Fi: kisa sifre reddedilir");
    for (int i = 0; i < 6; i++) wtap(&u, PASS_DEL);
    char all[96]; for (int i = 0; i < 95; i++) all[i] = (char)(32 + i); all[95] = 0;
    char half[49]; memcpy(half, all, 48); half[48] = 0;
    int missing = type_text(&u, half); check(!missing && !strcmp(u.password, half), "Wi-Fi: klavye 1. yari");
    u.password[0] = 0; missing = type_text(&u, all + 48); check(!missing && !strcmp(u.password, all + 48), "Wi-Fi: klavye 2. yari");
    u.password[0] = 0; u.keys = 0; type_text(&u, "Evim_2024!kedi"); wtap(&u, PASS_CASE); wshot(g, &u, d, "w_sifre");
    check(wtap(&u, PASS_OK) == WIFI_CONNECT && !strcmp(u.password, "Evim_2024!kedi"), "Wi-Fi: baglan");
    char c[8]; check(room_code("192.168.1.10", c) && !strcmp(c, "000266") && room_code("192.168.4.1:80", c) && !strcmp(c, "001025") && !room_code("", c), "oyun kodu");
    game_set_wifi("Superonline_WiFi_5G", ""); g->net = NET_HOST; g->state = ST_LOBBY; shot(g, d, "w_oda0"); game_set_address(g, "192.168.1.10"); shot(g, d, "w_oda");
    game_set_wifi("NUKLEER-A7", "12345678"); game_set_wifi_note("EV AĞI OLMADI (2006/74/12). TABLETİ BU AĞA BAĞLA"); game_set_address(g, "192.168.4.1"); shot(g, d, "w_oda_kendi");
    tap(g, 270, 18); check(game_take_wifi(g) && !game_take_wifi(g), "WI-FI dugmesi"); game_destroy(g);
}
#endif
int main(int argc, char** argv) {
#ifdef HD
    { FILE* f = fopen(VERI, "rb"); static uint8_t data[4 << 20]; check(f && fread(data, 1, sizeof data, f) > 1000, "veri.bin"); fclose(f); game_set_assets(data); }
#endif
    const char* d = argc > 1 ? argv[1] : ".";
    printf("Game yapisi: %zu bayt\n", sizeof(Game));
    SaveData s = {0};
    Game* g = game_create(&s, 5, false);
    shot(g, d, "1_menu");
    tap(g, 250, 140); check(g->map_id == 1, "harita secimi");
    tap(g, 250, 175); check(g->level == 2, "zorluk secimi");
    tap(g, 100, 215); check(g->state == ST_ACH, "basarim sayfasi"); shot(g, d, "2_basarim"); tap(g, 10, 10);
    tap(g, 100, 95); check(g->state == ST_PLAY, "oyna");
    game_destroy(g);
    for (int m = 0; m < 3; m++) { // haritalar: her yer ulasilabilir, mac biter
        g = begin(m, m); char n[20]; snprintf(n, 20, "3_harita%d", m);
        bool ok = true; for (int i = 0; i < SOLDIERS; i++) { int k = (int)g->s[i].y * MAP_N + (int)g->s[i].x; ok &= g->field[2][k] != 255 && g->field[!team_of(i)][k] != 255; }
        check(ok, "yollar acik");
        for (int i = 0; i < 60; i++) game_update(g, .03f, true, STICK_X, STICK_Y - 40);
        shot(g, d, n);
        bool nuked = false; float worst = 0;
        for (int i = 0; i < 9000 && g->state == ST_PLAY; i++) {
            // rastgele dokunan oyuncu
            bool down = (i / 25) % 4 != 3; int x = (i / 100 * 97) % 320, y = 40 + (i / 100 * 61) % 200;
            game_update(g, .03f, down, x, y);
            if (g->state == ST_PAUSE) tap(g, 160, 110);
            if (i % 40 == 0) { clock_t t = clock(); shot(g, d, "son"); worst = MAXF(worst, (float)(clock() - t)); }
            nuked |= g->ash;
            for (int k = 0; k < SOLDIERS; k++) if (solid(cell(g, (int)g->s[k].x, (int)g->s[k].y))) { check(false, "duvarin icinde asker"); k = 99; i = 99999; }
        }
        check(g->state == ST_END, "mac bitti"); check(nuked == (m > 0), "nukleer patladi (kolayda dusman atmaz)");
        printf("  skor %d-%d\n", g->score[0], g->score[1]);
        if (m == 0) shot(g, d, "9_son");
        game_destroy(g);
    }
    // Kaniyla gecmek: ayakta gecemez, kayarak gecer
    for (int slide = 0; slide < 2; slide++) {
        g = begin(0, 0); for (int i = 1; i < SOLDIERS; i++) { g->s[i].alive = false; g->s[i].respawn = 99; }
        Soldier* p = &g->s[0]; p->x = 22.7f; p->y = 14.5f; p->angle = 0; launch_nuke(g, 4); g->nuke = 1.2f; g->door = .4f;
        if (slide) { shot(g, d, "5_kapi"); tap(g, 290, 215); }
        for (int i = 0; i < 25; i++) { game_update(g, .03f, !slide, STICK_X, STICK_Y - 46); if (slide && i == 8) shot(g, d, "6_kayma"); }
        check(p->in_bunker == (bool)slide, slide ? "kayarak girer" : "ayakta giremez");
        for (int i = 0; i < 30; i++) game_update(g, .03f, false, 0, 0);
        check(p->alive == (bool)slide, slide ? "icerde yasar" : "disarda elenir");
        if (slide) { check(g->save.achievements & (1 << A_DOOR), "SON SANIYE basarimi"); check(g->save.achievements & (1 << A_SHELTER), "SIGINAKTA basarimi"); shot(g, d, "7_kurtuldu"); }
        game_destroy(g);
    }
    // Vurma, roket, ucak
    g = begin(0, 0); for (int i = 1; i < SOLDIERS; i++) { g->s[i].alive = false; g->s[i].respawn = 99; }
    Soldier *p = &g->s[0], *e = &g->s[5]; p->x = 10.5f; p->y = 15.5f; p->angle = 0; e->alive = true; e->hp = 100; e->x = 14.5f; e->y = 15.5f; e->think = 99;
    g->p[0].money = 5000; game_update(g, .03f, false, 0, 0); shot(g, d, "4_dusman");
    for (int i = 0; i < 20; i++) game_update(g, .03f, false, 0, 0);
    check(e->hp >= 100, "dusmana bakinca kendiliginden ates etmez"); e->x = 14.5f; e->y = 15.5f;
    game_update(g, .03f, true, FIRE_X + 30, FIRE_Y + 30); game_update(g, .03f, true, FIRE_X + 50, FIRE_Y + 30); check(p->angle > 0.15f, "ATES basiliyken kaydirinca doner"); p->angle = 0;
    for (int i = 0; i < 80 && e->alive; i++) { game_update(g, .03f, true, FIRE_X + 50, FIRE_Y + 30); if (i == 4) shot(g, d, "4_ates"); }
    check(!e->alive && g->p[0].kills == 1, "ATES dugmesiyle eleme"); game_update(g, .03f, false, 0, 0);
    e->alive = true; e->hp = 100; e->x = 10.5f; e->y = 13.5f; for (int i = 0; i < 30; i++) game_update(g, .03f, true, FIRE_X + 50, FIRE_Y + 30); // düşman yanda
    check(e->hp >= 100, "bakilmayan dusman vurulmaz"); game_update(g, .03f, false, 0, 0);
    e->alive = true; e->hp = 100; e->x = 15.5f; e->y = 15.5f; e->think = 99; tap(g, 290, 75);
    for (int i = 0; i < 40 && e->alive; i++) { game_update(g, .03f, false, 0, 0); if (i == 13) shot(g, d, "8_roket"); }
    check(!e->alive && (g->save.achievements & (1 << A_BOMB)), "roketle eleme");
    e->alive = true; e->hp = 100; e->x = 15.5f; e->y = 15.5f; tap(g, 290, 120);
    for (int i = 0; i < 80 && e->alive; i++) { e->x = 15.5f; e->y = 15.5f; game_update(g, .03f, false, 0, 0); if (i == 28) shot(g, d, "8_ucak"); }
    check(!e->alive && (g->save.achievements & (1 << A_AIR)), "ucakla eleme"); shot(g, d, "8_radyasyon");
    tap(g, 290, 165); check(g->nuke > 24, "nukleer atildi");
    game_destroy(g);
#if defined(HD) && !defined(HD_KUCUK)
    wifi_test(d);
#endif
    { Game* z = game_create(&s, 4, false); start_match(z); z->state = ST_PLAY; game_update(z, .03f, false, 0, 0); game_update(z, .03f, true, 230, 210); check(z->s[z->me].jump > 0, "ZIPLA dugmesi"); game_update(z, .1f, false, 0, 0); game_update(z, .1f, false, 0, 0); game_update(z, .1f, false, 0, 0); game_update(z, .1f, false, 0, 0); shot(z, d, "z_zipla"); game_destroy(z); }
    // Cok oyunculu: kutu + iki bagli oyuncu, mesajlar bellekten gecer
    g = game_create(&s, 9, false); g->level = 0; tap(g, 220, 95); check(g->state == ST_LOBBY && game_is_host(g), "oda acildi");
    tap(g, 160, 165); check(g->versus, "karsi karsiya secildi"); game_set_address(g, "192.168.1.20"); 
    Game* c[2]; int id[2]; uint8_t b[SNAPSHOT_MAX]; int big = 0;
    for (int i = 0; i < 2; i++) { c[i] = game_create(&s, 30 + i, false); game_start_client(c[i]); game_set_linked(c[i], true); id[i] = game_join(g); check(id[i] == i, "odaya girdi"); }
    shot(g, d, "a_oda"); shot(c[0], d, "b_bekleme"); tap(g, 220, 210); check(g->state == ST_PLAY, "kutu baslatti");
    for (int t = 0; t < 3000 && g->state == ST_PLAY; t++) {
        game_update(g, .03f, false, 0, 0);
        for (int i = 0; i < 2; i++) {
            if (t % 2 == 0) { int n = game_snapshot(g, id[i], b); big = n > big ? n : big; game_apply(c[i], b, n); }
            game_walk(c[i], 1, (t / 40 + i) % 3 - 1); game_turn(c[i], ((t / 30) % 3 - 1) * .05f);
            game_update(c[i], .03f, false, 0, 0);
            if (t == 100) game_button(c[i], 0);
            if (t == 60 && i == 0) { c[0]->s[4].alive = true; game_button(c[0], 4); }
            game_message(c[i], b); game_input(g, id[i], b, INPUT_SIZE);
        }
        static float host_z, friend_z; host_z = fmaxf(host_z, g->s[4].z); friend_z = fmaxf(friend_z, c[1]->s[4].z);
        if (t == 90) { printf("  ziplama %.2f %.2f\n", host_z, friend_z); check(host_z > .3f && friend_z > .3f && g->s[4].z == 0, "ziplama iki ekranda gorunur, sonra yere iner"); }
        if (t == 30) { check(c[0]->me == 4 && c[1]->me == 1, "karsi takimlar"); shot(c[0], d, "c_kirmizi"); check(dist2d(c[0]->s[4].x - g->s[4].x, c[0]->s[4].y - g->s[4].y) < .5f, "yer iki tarafta ayni"); }
        if (t == 32) { check(is_human(c[1], 0) && is_human(c[0], 4) && !is_human(c[1], 2), "arkadas taninir"); Soldier* m = &c[1]->s[0]; const Soldier old = *m; m->alive = true; m->x = c[1]->s[1].x + 3 * cosf(c[1]->s[1].angle); m->y = c[1]->s[1].y + 3 * sinf(c[1]->s[1].angle); shot(c[1], d, "d_arkadas"); m->x = c[1]->s[1].x - 3 * cosf(c[1]->s[1].angle + .6f); m->y = c[1]->s[1].y - 3 * sinf(c[1]->s[1].angle + .6f); shot(c[1], d, "d_arkadas_yan"); *m = old; }
        if (t == 101) { bool rocket = false; for (int k = 0; k < MAX_FX; k++) rocket |= g->fx[k].kind == FX_ROCKET || g->fx[k].kind == FX_BOOM; check(rocket, "uzaktaki oyuncunun roketi"); }
        if (t == 1400) { // uzaktaki oyuncunun kısa ateş basışı kutuya ulaşır
            for (int k = 0; k < 2; k++) { game_fire(c[0], true); game_fire(c[0], false); game_message(c[0], b); check((b[2] & 4) != 0, "ATES mesajda"); game_input(g, id[0], b, INPUT_SIZE); game_message(c[0], b); check((b[2] & 4) == 0, "ATES bir kez gider"); if (g->p[soldier_of(g, id[0])].fire_t > 0) break; }
            check(g->p[soldier_of(g, id[0])].fire_t > 0, "ATES kutuda islenir");
        }
        if (t == 1500) { check(c[0]->score[0] == g->score[0] || c[0]->score[0] + 1 >= g->score[0], "skor ayni"); g->p[4].money = 2500; int n = game_snapshot(g, 0, b); game_apply(c[0], b, n); if (!g->s[4].alive) { g->s[4].alive = true; g->s[4].hp = 100; c[0]->s[4].alive = true; } game_button(c[0], 2); game_message(c[0], b); game_input(g, 0, b, INPUT_SIZE); check(g->nuke > 24, "uzaktaki oyuncu nukleer atti"); }
        if (t == 2400) { check(g->ash && c[0]->ash && c[1]->ash, "patlama iki ekranda"); game_leave(g, 1); }
    }
    printf("  en buyuk mesaj %d bayt, skor %d-%d\n", big, g->score[0], g->score[1]); check(big + 8 <= SNAPSHOT_MAX, "mesaj sigiyor");
    for (int i = 0; i < 20000; i++) { for (int k = 0; k < (int)sizeof b; k++) b[k] = (uint8_t)rand(); b[0] = i & 1 ? MSG_STATE : MSG_INPUT; b[1] %= 6; b[2] %= 3; if (i & 1) { game_apply(c[1], b, sizeof b); game_update(c[1], .03f, false, 0, 0); if (i % 200 == 1) shot(c[1], d, "son"); } else { game_input(g, 0, b, INPUT_SIZE); game_update(g, .03f, false, 0, 0); } }
    check(true, "bozuk mesajlar cokertmiyor");
    for (int i = 0; i < 2; i++) game_destroy(c[i]);
    game_destroy(g);
    printf("%s\n", fails ? "SONUC: HATA VAR" : "SONUC: HEPSI GECTI"); return fails;
}
