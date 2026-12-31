set(KAYNAK "../../main/Source")
idf_component_register(SRCS "main.cpp" "${KAYNAK}/game.c" "${KAYNAK}/net.cpp"
    INCLUDE_DIRS "${KAYNAK}"
    PRIV_REQUIRES esp_lcd esp_driver_spi esp_driver_gpio esp_timer nvs_flash esp_wifi esp_netif esp_event esp_partition lwip
    EMBED_FILES "../sayfa.bin")
target_compile_definitions(${COMPONENT_LIB} PRIVATE HD=1)
if(DEFINED ENV{NS_TEST})
    target_compile_definitions(${COMPONENT_LIB} PRIVATE NS_TEST=1)
endif()
target_link_libraries(${COMPONENT_LIB} INTERFACE "-Wl,--wrap=esp_panic_handler")
