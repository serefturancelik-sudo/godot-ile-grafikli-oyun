include("$ENV{TACTILITY_SDK_PATH}/TactilitySDK.cmake")

tactility_component_register(
    SRCS Source/main.cpp Source/game.c
    REQUIRES lvgl-module lvgl-window-manager-module
)
# Çizim çok işlem gücü istiyor: hız için derle
set_source_files_properties(Source/game.c PROPERTIES COMPILE_OPTIONS "-O2;-ffast-math")
