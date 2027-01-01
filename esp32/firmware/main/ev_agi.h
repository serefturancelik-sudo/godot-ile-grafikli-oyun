// Modem DHCP ile adres vermezse kutu kendine adres bulur: modemi ARP ile arar, boş bir adres seçer.
#pragma once
#include <esp_netif.h>
#include <esp_netif_net_stack.h>
#include <esp_timer.h>
#include <freertos/FreeRTOS.h>
#include <freertos/task.h>
#include <lwip/dhcp.h>
#include <lwip/etharp.h>
#include <lwip/netif.h>

struct ArpJob { netif* net; ip4_addr_t ip; bool ask, known; };
static esp_err_t arp_job(void* p) { // lwIP yalnız kendi görevinden çağrılabilir
    auto* j = static_cast<ArpJob*>(p);
    if (j->ask) etharp_query(j->net, &j->ip, nullptr);
    eth_addr* mac;
    const ip4_addr_t* found;
    j->known = etharp_find_addr(j->net, &j->ip, &mac, &found) >= 0;
    return ESP_OK;
}
static bool arp(esp_netif_t* n, uint32_t ip, bool ask) {
    ArpJob j = { static_cast<netif*>(esp_netif_get_netif_impl(n)), { ip }, ask, false };
    return j.net && esp_netif_tcpip_exec(arp_job, &j) == ESP_OK && j.known;
}
/** Adreslerden ilk cevap vereni döndürür, hiçbiri vermezse 0 */
static uint32_t who_answers(esp_netif_t* n, const uint32_t* ips, int count) {
    for (int t = 0; t < 12; t++) {
        for (int i = 0; i < count; i++) if (ips[i] && arp(n, ips[i], t % 4 == 0)) return ips[i];
        vTaskDelay(pdMS_TO_TICKS(100));
    }
    return 0;
}
/** DHCP'nin hangi adımda kaldığı: 6 modem hiç cevap vermedi, 1 istek cevapsız, 8 adres denetleniyor, 12 çakışma */
static int dhcp_step(esp_netif_t* n) {
    auto* net = static_cast<netif*>(esp_netif_get_netif_impl(n));
    const dhcp* d = net ? netif_dhcp_data(net) : nullptr;
    return d ? d->state : 0;
}
struct OfferJob { netif* net; uint32_t ip, server; };
static esp_err_t offer_job(void* p) {
    auto* j = static_cast<OfferJob*>(p);
    const dhcp* d = netif_dhcp_data(j->net);
    if (d && d->state == 1) { j->ip = d->offered_ip_addr.addr; j->server = ip_2_ip4(&d->server_ip_addr)->addr; }
    return ESP_OK;
}
/** Modem adres teklif etti ama isteğe onay (ACK) yollamıyor: o adres zaten bu kutuya ayrıldı, onaysız kullanılır */
static bool take_offer(esp_netif_t* n) {
    OfferJob j = { static_cast<netif*>(esp_netif_get_netif_impl(n)), 0, 0 };
    if (!j.net || esp_netif_tcpip_exec(offer_job, &j) != ESP_OK || !j.ip || !j.server) return false;
    esp_netif_ip_info_t ip = {};
    ip.ip.addr = j.ip;
    ip.gw.addr = j.server;
    ip.netmask.addr = (j.ip ^ j.server) & ESP_IP4TOADDR(255, 255, 255, 0) ? ESP_IP4TOADDR(255, 255, 0, 0) : ESP_IP4TOADDR(255, 255, 255, 0);
    esp_netif_dhcpc_stop(n);
    if (esp_netif_set_ip_info(n, &ip) == ESP_OK) return true;
    esp_netif_dhcpc_start(n);
    return false;
}
/** old: aynı ağda daha önce alınmış adres (yoksa gw 0). Başarılıysa GOT_IP olayı DHCP'deki gibi gelir. */
static bool own_address(esp_netif_t* n, const esp_netif_ip_info_t& old, const uint32_t* gateways, int count, int seed) {
    esp_netif_ip_info_t ip = old;
    if (!old.gw.addr || !who_answers(n, &old.gw.addr, 1)) {
        ip.gw.addr = who_answers(n, gateways, count);
        if (!ip.gw.addr) return false;
        ip.netmask.addr = ESP_IP4TOADDR(255, 255, 255, 0);
        for (int k = 0;; k++) {
            if (k == 4) return false;
            ip.ip.addr = (ip.gw.addr & ip.netmask.addr) | static_cast<uint32_t>(200 + (seed + k * 13) % 50) << 24;
            if (!who_answers(n, &ip.ip.addr, 1)) break; // kimse kullanmıyor
        }
    }
    esp_netif_dhcpc_stop(n);
    if (esp_netif_set_ip_info(n, &ip) == ESP_OK) return true;
    esp_netif_dhcpc_start(n);
    return false;
}
