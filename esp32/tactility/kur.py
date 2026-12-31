#!/usr/bin/env python3
"""Oyunu Tactility'nin kaynak koduna yerleşik uygulama olarak ekler ve kart tanımını kopyalar.
Kullanım: kur.py <Tactility klasörü>   (Tactility 0.12, commit 51cb7cf ile denendi)
Sonra Tactility klasöründe: python device.py cipil-esp32 && idf.py build"""
import os, shutil, sys
T = sys.argv[1]; B = os.path.dirname(os.path.abspath(__file__)); K = os.path.join(B, "../main/Source")
shutil.copytree(B + "/Devices/cipil-esp32", T + "/Devices/cipil-esp32", dirs_exist_ok=True)
H = T + "/Modules/nukleer-savasi"; os.makedirs(H, exist_ok=True)
for f in ("game.c", "game.h", "hd.h", "veri.h", "maps.h", "font.h", "net.cpp", "net.h", "main.cpp"): shutil.copy(f"{K}/{f}", H)
for f in ("veri.bin", "oyun-hd.html.gz"): shutil.copy(f"{B}/{f}", H)
open(H + "/CMakeLists.txt", "w").write("""idf_component_register(SRCS main.cpp net.cpp game.c INCLUDE_DIRS .
    REQUIRES TactilityKernel TactilityFreeRtos app-module lvgl-module lvgl-window-manager-module lwip
    EMBED_FILES veri.bin oyun-hd.html.gz)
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
