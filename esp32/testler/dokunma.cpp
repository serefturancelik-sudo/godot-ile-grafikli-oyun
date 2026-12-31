// g++ -std=c++20 -I../main/Source dokunma.cpp && ./a.out   Gürültülü sahte çiple dokunma denemesi
#include "dokunma.h"
#include <cstdio>
#include <random>
static std::mt19937 rng(7);
static int rnd(int a, int b) { return a + (int)(rng() % (unsigned)(b - a + 1)); }
static int fails;
static void check(bool ok, const char* what) { printf("%s %s\n", ok ? "GECTI" : "KALDI", what); fails += !ok; }
struct Chip { // finger: basılı mı; miss: temas kopması (binde); spike: hatalı ölçüm (binde); z: basınç ölçümü var mı
    bool finger = false, z = true; int x = 2000, y = 2000, miss = 0, spike = 0; bool lost = false;
    int operator()(int c) {
        const bool on = finger && !lost;
        switch (c & 0xF0) {
            case 0xB0: return z && on ? 700 + rnd(-60, 60) : rnd(0, 8);
            case 0xC0: return z && on ? 2600 + rnd(-90, 90) : 4095 - rnd(0, 8);
            default: if (!on || rnd(0, 999) < spike) return rnd(0, 4095);
                return ((c & 0x40) ? x : y) + rnd(-25, 25);
        }
    }
};
int main() {
    for (int z = 1; z >= 0; z--) {
        Chip chip; chip.z = z; TouchFilter t; uint32_t ms = 0;
        auto run = [&](int n, auto f) { for (int i = 0; i < n; i++) { ms += 20; chip.lost = rnd(0, 999) < chip.miss; t.update(chip, ms); f(); } };
        printf("-- basinc olcumu %s\n", z ? "var" : "yok");
        int ghost = 0; run(20000, [&] { ghost += t.down; });
        if (z) check(ghost < 40, "parmak yokken dokunma uydurmaz (en kotu hal: cip tamamen rastgele)"); else printf("   hayalet %d/20000\n", ghost);
        int taps = 0, wrong = 0; chip.miss = 60; chip.spike = 60;
        for (int i = 0; i < 1000; i++) {
            chip.x = rnd(300, 3800); chip.y = rnd(300, 3800); chip.finger = true; int starts = 0; bool was = t.down;
            run(8, [&] { if (t.down && !was) { starts++; if (abs(t.x - chip.x) > 120 || abs(t.y - chip.y) > 120) wrong++; } was = t.down; });
            taps += starts == 1; chip.finger = false; run(8, [] {});
        }
        printf("   1000 kisa dokunus: %d algilandi, %d yanlis yer\n", taps, wrong);
        check(taps >= 990 && wrong <= (z ? 0 : 10), "kisa dokunuslar bir kez ve dogru yerde algilanir");
        chip.finger = true; run(5, [] {}); int drops = 0, far_off = 0;
        run(5000, [&] { chip.x = 1400 + abs((int)(ms / 20 % 200) - 100) * 12; drops += !t.down; far_off += t.down && abs(t.x - chip.x) > 250; });
        printf("   surukleme: %d kopma, %d sapma (5000 okuma)\n", drops, far_off);
        check(drops <= 5, "suruklerken parmak kalkti sanilmaz");
        chip.finger = false; chip.miss = 0; run(6, [] {}); if (z) check(!t.down, "parmak kalkinca birakir");
    }
    return fails != 0;
}
