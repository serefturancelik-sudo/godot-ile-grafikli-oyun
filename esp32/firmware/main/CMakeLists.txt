set(KAYNAK "../../main/Source")
if(DEFINED ENV{NS_SIM})
    set(SIM "../../testler/sahte_wifi.cpp")
    set(SIM_GEREK esp_eth)
endif()
idf_component_register(SRCS "main.cpp" "${KAYNAK}/game.c" "${KAYNAK}/net.cpp" ${SIM}
    INCLUDE_DIRS "${KAYNAK}"
    PRIV_REQUIRES esp_lcd esp_driver_spi esp_driver_gpio esp_timer nvs_flash esp_wifi esp_netif esp_event esp_partition lwip ${SIM_GEREK}
    EMBED_FILES "../sayfa.bin")
target_compile_definitions(${COMPONENT_LIB} PRIVATE HD=1)
if(DEFINED ENV{NS_TEST})
    target_compile_definitions(${COMPONENT_LIB} PRIVATE NS_TEST=1)
endif()
target_link_libraries(${COMPONENT_LIB} INTERFACE "-Wl,--wrap=esp_panic_handler")
if(DEFINED ENV{NS_SIM}) # testler/kutu_sim.py
    target_compile_definitions(${COMPONENT_LIB} PRIVATE NS_SIM=1)
    foreach(f esp_netif_create_default_wifi_sta esp_netif_create_default_wifi_ap esp_wifi_init esp_wifi_deinit esp_wifi_set_mode esp_wifi_set_config esp_wifi_start esp_wifi_stop
            esp_wifi_connect esp_wifi_disconnect esp_wifi_scan_start esp_wifi_scan_get_ap_records esp_wifi_set_mac esp_wifi_set_max_tx_power esp_wifi_set_country_code
            esp_wifi_set_ps esp_wifi_disable_pmf_config esp_wifi_set_protocol esp_wifi_set_bandwidth)
        target_link_libraries(${COMPONENT_LIB} INTERFACE "-Wl,--wrap=${f}")
    endforeach()
endif()
