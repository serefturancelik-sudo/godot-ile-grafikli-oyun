include("$ENV{TACTILITY_SDK_PATH}/TactilitySDK.cmake")

tactility_component_register(
    SRCS Source/main.cpp Source/net.cpp Source/game.c
    REQUIRES lwip esp_netif lvgl-module lvgl-window-manager-module
)
# Kod RAM'e yüklenir: küçük derle (ağır çizim işlevleri game.c içinde HOT ile hızlandırılır)
set_source_files_properties(Source/game.c Source/net.cpp Source/main.cpp PROPERTIES COMPILE_OPTIONS "-Os;-ffast-math")
