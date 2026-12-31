// XPT2046 dokunma çipinin gürültüsünü ayıklar. İki yazılım da (Tactility'li ve yalnız oyun) bunu kullanır.
//  - Basınç ölçülür: parmak yokken çip boşta kalır ve rastgele konumlar verebilir.
//  - 5 ölçümün ortancası alınır; ölçümler birbirini tutmuyorsa okuma atılır.
//  - Tek okuma kaçınca parmak kalkmış sayılmaz; uzağa sıçrayan tek okuma da yok sayılır.
#pragma once
#include <stdint.h>
#include <stdlib.h>

struct TouchFilter {
    bool down = false;
    int x = 0, y = 0; // ham konum, 0-4095

    /** command: çipe bir bayt yollayıp 12 bitlik cevabı döndürür. ms: şimdiki zaman. Parmak basılıysa true. */
    template <typename Command> bool update(Command&& command, uint32_t ms) {
        int nx = 0, ny = 0;
        if (!sample(command, &nx, &ny)) {
            pending = false;
            if (down && ms - last_ms >= RELEASE_MS) down = false;
            return down;
        }
        const bool far_away = abs(nx - x) > JUMP || abs(ny - y) > JUMP;
        if (!down || far_away) { // yeni yer: ikinci okuma da aynı yeri göstermeli
            const bool same = pending && abs(nx - pending_x) < SAME && abs(ny - pending_y) < SAME;
            pending = true; pending_x = nx; pending_y = ny;
            if (!same) {
                if (down && ms - last_ms >= RELEASE_MS) down = false;
                return down;
            }
            x = nx; y = ny;
        } else { // titremeyi yumuşat, hızlı hareketi geciktirme
            const bool still = abs(nx - x) < SAME / 4 && abs(ny - y) < SAME / 4;
            x += still ? (nx - x) / 4 : nx - x;
            y += still ? (ny - y) / 4 : ny - y;
        }
        pending = false;
        down = true;
        last_ms = ms;
        return true;
    }

    /** Yeni bir dokunuş göründü, ikinci okuma bekleniyor: birkaç ms sonra yeniden okunursa kısa dokunuş kaçmaz */
    bool waiting() const { return pending; }

private:
    static constexpr int SAMPLES = 5, SPREAD = 250, SAME = 300, JUMP = 900, PRESS = 250, HOLD = 120;
    static constexpr uint32_t RELEASE_MS = 80;
    bool pending = false, pressure_works = false;
    int pending_x = 0, pending_y = 0;
    uint32_t last_ms = 0;

    static void insert(int* list, int n, int v) {
        for (; n > 0 && list[n - 1] > v; n--) list[n] = list[n - 1];
        list[n] = v;
    }

    template <typename Command> bool sample(Command&& command, int* out_x, int* out_y) {
        const int z1 = command(0xB1), pressure = z1 + 4095 - command(0xC1);
        command(0xD1); // sürücü yön değiştirdi, ilk ölçüm atılır
        int sx[SAMPLES], sy[SAMPLES];
        for (int i = 0; i < SAMPLES; i++) {
            insert(sx, i, command(0xD1));
            insert(sy, i, command(i == SAMPLES - 1 ? 0x90 : 0x91)); // son komut çipi uyutur
        }
        const int mx = sx[SAMPLES / 2], my = sy[SAMPLES / 2];
        if (mx < 130 || mx > 3980 || my < 130 || my > 3980) return false;
        if (sx[SAMPLES - 2] - sx[1] > SPREAD || sy[SAMPLES - 2] - sy[1] > SPREAD) return false; // uçtaki ikişer ölçüme bakılmaz
        const bool pressed = z1 > 20 && pressure > (down ? HOLD : PRESS);
        if (pressed) pressure_works = true;
        if (!pressed && pressure_works) return false; // basınç ölçümü çalışmayan çiplerde yalnız konuma güvenilir
        *out_x = mx; *out_y = my;
        return true;
    }
};
