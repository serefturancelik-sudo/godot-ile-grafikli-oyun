#!/usr/bin/env python3
"""Oyunu Tactility'nin kaynak koduna yerleşik uygulama olarak ekler ve kart tanımını kopyalar.
Kullanım: kur.py <Tactility klasörü>   (Tactility 0.12, commit 51cb7cf ile denendi)
Sonra Tactility klasöründe: python device.py cipil-esp32 && idf.py build"""
import os, shutil, sys
T = sys.argv[1]; B = os.path.dirname(os.path.abspath(__file__)); K = os.path.join(B, "../main/Source")
shutil.copytree(B + "/Devices/cipil-esp32", T + "/Devices/cipil-esp32", dirs_exist_ok=True)
H = T + "/Modules/nukleer-savasi"; os.makedirs(H, exist_ok=True)
for f in ("game.c", "game.h", "hd.h", "veri.h", "maps.h", "font.h", "net.cpp", "net.h", "uzak.h", "main.cpp"): shutil.copy(f"{K}/{f}", H)
for f in ("veri.bin", "sayfa.bin"): shutil.copy(f"{B}/{f}", H)
open(H + "/CMakeLists.txt", "w").write("""idf_component_register(SRCS main.cpp net.cpp game.c INCLUDE_DIRS .
    REQUIRES TactilityKernel TactilityFreeRtos app-module lvgl-module lvgl-window-manager-module lwip esp_netif
    EMBED_FILES veri.bin sayfa.bin)
target_compile_definitions(${COMPONENT_LIB} PRIVATE HD=1 HD_KUCUK=1)
target_compile_options(${COMPONENT_LIB} PRIVATE -ffast-math)
""")

def ekle(dosya, once, yeni):
    p = f"{T}/{dosya}"; s = open(p, encoding="utf-8").read()
    if yeni in s: return
    assert s.count(once) == 1, (dosya, once)
    open(p, "w", encoding="utf-8").write(s.replace(once, yeni + once))

def sil(dosya, *satirlar): # LoRa ağları: bu kartta radyo yok, yeri oyuna kalır
    p = f"{T}/{dosya}"; s = open(p, encoding="utf-8").read()
    for x in satirlar: s = s.replace(x, "")
    open(p, "w", encoding="utf-8").write(s)

sil("Tactility/CMakeLists.txt", "    mesh-meshcore-module\n", "    mesh-meshtastic-module\n")
for f in ("InitModules", "InitServices"):
    sil(f"Tactility/Source/{f}.cpp", "#include <mesh_meshcore/module.h>\n", "#include <mesh_meshtastic/module.h>\n",
        "    &mesh_meshcore_module,\n", "    &mesh_meshtastic_module,\n",
        "    check(module_ensure_started(&mesh_meshcore_module) == ERROR_NONE);\n", "    check(module_ensure_started(&mesh_meshtastic_module) == ERROR_NONE);\n")
# Dokunma sürücüsü: orijinali basıncı ölçmez, gürültüyü ortalamaya katar. Okuma kısmı dokunma.h ile değiştirilir.
D = "Drivers/xpt2046-softspi-module/source/"; shutil.copy(K + "/dokunma.h", f"{T}/{D}")
p = f"{T}/{D}xpt2046_softspi.cpp"; s = open(p, encoding="utf-8").read()
if "dokunma.h" not in s:
    def degis(a, b):
        global s
        assert s.count(a) == 1, a
        s = s.replace(a, b)
    degis("#include <cstdlib>\n", "#include <cstdlib>\n#include <new>\n#include \"dokunma.h\"\n")
    degis("    bool touched;\n", "    bool touched;\n    TouchFilter filter;\n")
    i = s.index("    int total_x = 0;"); j = s.index("    int mapped_x = (raw_x")
    s = s[:i] + """    const auto now = [] { return static_cast<uint32_t>(xTaskGetTickCount() * portTICK_PERIOD_MS); };
    const auto command = [internal](uint8_t value) { return read_touch_command(internal, value); };
    internal->touched = internal->filter.update(command, now());
    if (internal->filter.waiting()) {
        delay_millis(4);
        internal->touched = internal->filter.update(command, now());
    }
    if (!internal->touched) {
        return ERROR_NONE;
    }

    const int raw_x = internal->filter.x / 2; // eski ölçek: kayıtlı dokunma ayarı geçerli kalsın
    const int raw_y = internal->filter.y / 2;

""" + s[j:]
    degis("// region Power supply\n", """// Cevabın 12 bitini de okur; read_spi_command ilk boş biti de saydığı için son biti kaçırır
static int read_touch_command(Xpt2046SoftSpiInternal* internal, uint8_t command) {
    int result = 0;
    gpio_descriptor_set_level(internal->cs, true);
    delay_micros(1);
    for (int i = 7; i >= 0; i--) {
        gpio_descriptor_set_level(internal->mosi, (command & (1 << i)) != 0);
        delay_micros(1);
        gpio_descriptor_set_level(internal->sck, true);
        delay_micros(1);
        gpio_descriptor_set_level(internal->sck, false);
    }
    delay_micros(1);
    for (int i = 0; i < 13; i++) { // ilk bit boştur
        bool level = false;
        gpio_descriptor_set_level(internal->sck, true);
        delay_micros(1);
        gpio_descriptor_get_level(internal->miso, &level);
        gpio_descriptor_set_level(internal->sck, false);
        delay_micros(1);
        result = result << 1 | (level ? 1 : 0);
    }
    gpio_descriptor_set_level(internal->cs, false);
    return result & 0xFFF;
}

// region Power supply
""")
    for x in ("CMD_READ_X = 0xD0", "CMD_READ_Y = 0x90"): degis(f"constexpr uint8_t {x};\n", "")
    for x in ("RAW_VALID_MIN = 100", "RAW_VALID_MAX = 3900", "SAMPLE_COUNT = 8"): degis(f"constexpr int {x};\n", "")
    open(p, "w", encoding="utf-8").write(s)
ekle("Tactility/CMakeLists.txt", "    app-hub-module\n", "    nukleer-savasi\n")
ekle("Tactility/Source/InitApps.cpp", "// List of all apps excluding Boot app", '''extern "C" int nukleer_main(int, char**);
static const ::AppManifest nukleer_manifest = {
    .id = "cipilgames.nukleersavasi",
    .name = "Nukleer Savasi",
    .category = APP_CATEGORY_USER,
    .location = { APP_LOCATION_MEMORY, reinterpret_cast<void*>(nukleer_main) },
    .flags = 0,
    .stack = {},
    .menu_category = APP_MENU_CATEGORY_GAMES
};

''')
ekle("Tactility/Source/InitApps.cpp", "    app_manager_add(&app::files::manifest);", "    app_manager_add(&nukleer_manifest);\n")
