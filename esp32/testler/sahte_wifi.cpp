// Yalnız deneme (NS_SIM): QEMU'da Wi-Fi çipi yok. esp_wifi_* çağrıları burada karşılanır, paketler sanal ağ kartından
// geçer; kutunun geri kalanı (menü, bağlanma, adres arama, oda) gerçek koddur. Dokunma ve resim seri porttan verilir.
#include <atomic>
#include <esp_eth.h>
#include <esp_eth_mac_openeth.h>
#include <esp_event.h>
#include <esp_mac.h>
#include <esp_netif.h>
#include <esp_timer.h>
#include <esp_wifi.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct Modem { const char *name, *password; int8_t rssi; uint8_t channel; };
static const Modem MODEMS[] = { { "Telefon", "telefon12", -50, 6 }, { "EvAgi_X1", "Dogru_Sifre9", -71, 1 }, { "FiberEv_2.4GHz", "fiber_sifre1", -77, 11 }, { "Komsu", "bilinmez123", -85, 3 } };
static constexpr int COUNT = 4;
static std::atomic<int> present { 0b1110 };   // açık modemler: "A maske"
static std::atomic<int> kick { 0 };           // bağlandıktan sonra kaç kez atılacak: "X sayı"
static std::atomic<bool> joined;
static bool started, was_ap;
static wifi_mode_t mode;
static wifi_config_t wanted;
static esp_eth_handle_t eth;
static esp_netif_t *sta, *ap;
static esp_timer_handle_t later;
struct Driver { esp_netif_driver_base_t base; };
static Driver sta_driver, ap_driver;

static void post(int id, const void* data = nullptr, size_t size = 0) { esp_event_post(WIFI_EVENT, id, data, size, portMAX_DELAY); }
static void drop(int reason) {
    joined = false;
    wifi_event_sta_disconnected_t e = {};
    e.reason = static_cast<uint8_t>(reason);
    post(WIFI_EVENT_STA_DISCONNECTED, &e, sizeof(e));
}
static void answer(void*) { // modemin cevabı
    if (joined) { if (kick > 0) { kick = kick - 1; drop(WIFI_REASON_AUTH_EXPIRE); } return; }
    const char* ssid = reinterpret_cast<const char*>(wanted.sta.ssid);
    for (int i = 0; i < COUNT; i++) {
        if (!(present >> i & 1) || strncmp(MODEMS[i].name, ssid, 32) != 0) continue;
        if (strncmp(MODEMS[i].password, reinterpret_cast<const char*>(wanted.sta.password), 64) != 0) { drop(WIFI_REASON_4WAY_HANDSHAKE_TIMEOUT); return; }
        joined = true;
        wifi_event_sta_connected_t e = {};
        post(WIFI_EVENT_STA_CONNECTED, &e, sizeof(e));
        printf("SIM girdi %s\n", ssid);
        if (kick > 0) esp_timer_start_once(later, 2000000);
        return;
    }
    drop(WIFI_REASON_NO_AP_FOUND);
}
static esp_err_t transmit(void* h, void* data, size_t size) {
    if (h == &sta_driver ? !joined : !(started && mode == WIFI_MODE_AP)) return ESP_ERR_INVALID_STATE;
    return esp_eth_transmit(eth, data, size);
}
static esp_err_t attached(esp_netif_t* n, void* h) {
    auto* d = static_cast<Driver*>(h);
    d->base.netif = n;
    esp_netif_driver_ifconfig_t c = {};
    c.handle = h;
    c.transmit = transmit;
    c.transmit_wrap = [](void* h, void* data, size_t size, void*) { return transmit(h, data, size); };
    c.driver_free_rx_buffer = [](void*, void* b) { free(b); };
    return esp_netif_set_driver_config(n, &c);
}
static esp_err_t receive(esp_eth_handle_t, uint8_t* data, uint32_t size, void*) {
    esp_netif_t* to = !started ? nullptr : mode == WIFI_MODE_AP ? ap : joined ? sta : nullptr;
    if (to) return esp_netif_receive(to, data, size, data);
    free(data);
    return ESP_OK;
}
static void open_card() {
    if (eth) return;
    eth_mac_config_t m = ETH_MAC_DEFAULT_CONFIG();
    eth_phy_config_t p = ETH_PHY_DEFAULT_CONFIG();
    p.autonego_timeout_ms = 100;
    esp_eth_config_t c = ETH_DEFAULT_CONFIG(esp_eth_mac_new_openeth(&m), esp_eth_phy_new_generic(&p));
    ESP_ERROR_CHECK(esp_eth_driver_install(&c, &eth));
    bool all = true;
    esp_eth_ioctl(eth, ETH_CMD_S_PROMISCUOUS, &all);
    esp_eth_update_input_path(eth, receive, nullptr);
    esp_eth_start(eth);
    esp_timer_create_args_t t = {};
    t.callback = answer;
    t.name = "modem";
    esp_timer_create(&t, &later);
}
static void use(esp_netif_t* n, int id, void (*action)(void*, esp_event_base_t, int32_t, void*)) { esp_event_handler_register(WIFI_EVENT, id, action, n); }

extern "C" {
esp_netif_t* __wrap_esp_netif_create_default_wifi_sta() {
    open_card();
    esp_netif_config_t c = ESP_NETIF_DEFAULT_WIFI_STA();
    sta = esp_netif_new(&c);
    sta_driver.base.post_attach = attached;
    esp_netif_attach(sta, &sta_driver);
    use(sta, WIFI_EVENT_STA_START, esp_netif_action_start); use(sta, WIFI_EVENT_STA_STOP, esp_netif_action_stop);
    use(sta, WIFI_EVENT_STA_CONNECTED, esp_netif_action_connected); use(sta, WIFI_EVENT_STA_DISCONNECTED, esp_netif_action_disconnected);
    esp_event_handler_register(IP_EVENT, IP_EVENT_STA_GOT_IP, esp_netif_action_got_ip, sta);
    esp_event_handler_register(IP_EVENT, IP_EVENT_STA_GOT_IP, [](void*, esp_event_base_t, int32_t, void* d) { auto* e = static_cast<ip_event_got_ip_t*>(d); printf("SIM adres " IPSTR "\n", IP2STR(&e->ip_info.ip)); }, nullptr);
    return sta;
}
esp_netif_t* __wrap_esp_netif_create_default_wifi_ap() {
    open_card();
    esp_netif_config_t c = ESP_NETIF_DEFAULT_WIFI_AP();
    ap = esp_netif_new(&c);
    ap_driver.base.post_attach = attached;
    esp_netif_attach(ap, &ap_driver);
    use(ap, WIFI_EVENT_AP_START, esp_netif_action_start); use(ap, WIFI_EVENT_AP_STOP, esp_netif_action_stop);
    return ap;
}
esp_err_t __wrap_esp_wifi_init(const wifi_init_config_t*) { return ESP_OK; }
esp_err_t __wrap_esp_wifi_deinit() { return ESP_OK; }
esp_err_t __wrap_esp_wifi_set_mode(wifi_mode_t m) { mode = m; return ESP_OK; }
esp_err_t __wrap_esp_wifi_set_config(wifi_interface_t i, wifi_config_t* c) { if (i == WIFI_IF_STA) wanted = *c; return ESP_OK; }
esp_err_t __wrap_esp_wifi_start() {
    if (started) return ESP_OK;
    uint8_t mac[6];
    esp_read_mac(mac, mode == WIFI_MODE_AP ? ESP_MAC_WIFI_SOFTAP : ESP_MAC_WIFI_STA);
    if (mode == WIFI_MODE_AP) esp_netif_set_mac(ap, mac);
    else { uint8_t now[6] = {}; if (esp_netif_get_mac(sta, now) != ESP_OK || !(now[0] & 2)) esp_netif_set_mac(sta, mac); }
    started = true;
    was_ap = mode == WIFI_MODE_AP;
    post(was_ap ? WIFI_EVENT_AP_START : WIFI_EVENT_STA_START);
    printf("SIM %s acildi\n", was_ap ? "kendi agi" : "alici");
    return ESP_OK;
}
esp_err_t __wrap_esp_wifi_stop() {
    if (!started) return ESP_OK;
    if (later) esp_timer_stop(later);
    if (joined) drop(WIFI_REASON_ASSOC_LEAVE);
    started = false;
    post(was_ap ? WIFI_EVENT_AP_STOP : WIFI_EVENT_STA_STOP);
    return ESP_OK;
}
esp_err_t __wrap_esp_wifi_connect() {
    if (!started || mode != WIFI_MODE_STA) return ESP_ERR_WIFI_NOT_STARTED;
    esp_timer_stop(later);
    return esp_timer_start_once(later, 600000);
}
esp_err_t __wrap_esp_wifi_disconnect() {
    if (!started) return ESP_ERR_WIFI_NOT_STARTED;
    esp_timer_stop(later);
    if (joined) drop(WIFI_REASON_ASSOC_LEAVE);
    return ESP_OK;
}
static char scan_name[33];
esp_err_t __wrap_esp_wifi_scan_start(const wifi_scan_config_t* c, bool) {
    if (!started) return ESP_ERR_WIFI_NOT_STARTED;
    snprintf(scan_name, sizeof(scan_name), "%s", c && c->ssid ? reinterpret_cast<const char*>(c->ssid) : "");
    vTaskDelay(pdMS_TO_TICKS(800));
    return ESP_OK;
}
esp_err_t __wrap_esp_wifi_scan_get_ap_records(uint16_t* n, wifi_ap_record_t* out) {
    int k = 0;
    for (int i = 0; i < COUNT && k < *n; i++) {
        if (!(present >> i & 1) || (*scan_name && strcmp(scan_name, MODEMS[i].name) != 0)) continue;
        wifi_ap_record_t& r = out[k++];
        r = {};
        strcpy(reinterpret_cast<char*>(r.ssid), MODEMS[i].name);
        r.rssi = MODEMS[i].rssi;
        r.primary = MODEMS[i].channel;
        r.bssid[5] = static_cast<uint8_t>(i + 1);
        r.authmode = WIFI_AUTH_WPA_WPA2_PSK;
    }
    *n = static_cast<uint16_t>(k);
    return ESP_OK;
}
esp_err_t __wrap_esp_wifi_set_mac(wifi_interface_t, const uint8_t* mac) { printf("SIM ikinci MAC\n"); return esp_netif_set_mac(sta, const_cast<uint8_t*>(mac)); }
esp_err_t __wrap_esp_wifi_set_max_tx_power(int8_t) { return ESP_OK; }
esp_err_t __wrap_esp_wifi_set_country_code(const char*, bool) { return ESP_OK; }
esp_err_t __wrap_esp_wifi_set_ps(wifi_ps_type_t) { return ESP_OK; }
esp_err_t __wrap_esp_wifi_disable_pmf_config(wifi_interface_t) { return ESP_OK; }
esp_err_t __wrap_esp_wifi_set_protocol(wifi_interface_t, uint8_t) { return ESP_OK; }
esp_err_t __wrap_esp_wifi_set_bandwidth(wifi_interface_t, wifi_bandwidth_t) { return ESP_OK; }
}

/** Seri porttan gelen satırlar: "T x y" dokun, "K" ekranın resmini yaz, "A maske", "X sayı" */
bool sim_touch(int* x, int* y, bool* dump) {
    static char line[32];
    static int n, tx, ty;
    static int64_t until;
    static bool ready;
    if (!ready) { ready = true; fcntl(fileno(stdin), F_SETFL, O_NONBLOCK); }
    for (int c; (c = getchar()) != EOF;) {
        if (c != '\n' && c != '\r') { if (n < 31) line[n++] = static_cast<char>(c); continue; }
        line[n] = 0;
        n = 0;
        int v;
        if (sscanf(line, "T %d %d", &tx, &ty) == 2) { until = esp_timer_get_time() + 90000; printf("SIM dokundu %d %d\n", tx, ty); }
        else if (line[0] == 'K') *dump = true;
        else if (sscanf(line, "A %d", &v) == 1) present = v;
        else if (sscanf(line, "X %d", &v) == 1) kick = v;
    }
    clearerr(stdin);
    *x = tx;
    *y = ty;
    return esp_timer_get_time() < until;
}
