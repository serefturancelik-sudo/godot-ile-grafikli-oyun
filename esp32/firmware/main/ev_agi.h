// Modem DHCP ile adres vermezse kutu kendine adres bulur. Sırayla: modemin teklif ettiği adres, aynı ağda
// daha önce teklif edilmiş adres, ağda duyulan cihazların ya da ARP'ye cevap veren modemin aralığından boş bir adres.
#pragma once
#include <atomic>
#include <esp_netif.h>
#include <esp_netif_net_stack.h>
#include <esp_timer.h>
#include <freertos/FreeRTOS.h>
#include <freertos/task.h>
#include <lwip/dhcp.h>
#include <lwip/etharp.h>
#include <lwip/netif.h>
#include <string.h>

// ---- Ağı dinleme: gelen her paketin göndereni, modemin hangi adres aralığını kullandığını söyler ----
static std::atomic<int> heard_count;
static std::atomic<uint32_t> heard_ip;
static netif_input_fn real_input;
static err_t listening_input(pbuf* p, netif* net) {
    const auto* f = static_cast<const uint8_t*>(p->payload);
    heard_count = heard_count + 1;
    const int at = p->len < 42 ? 0 : f[12] == 8 && f[13] == 6 ? 28 : f[12] == 8 && f[13] == 0 ? 26 : 0; // ARP : IPv4
    if (at) {
        const uint8_t* a = f + at;
        if ((a[0] == 192 && a[1] == 168) || a[0] == 10 || (a[0] == 172 && a[1] >= 16 && a[1] < 32)) { uint32_t ip; memcpy(&ip, a, 4); heard_ip = ip; }
    }
    return real_input(p, net);
}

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
/** DHCP'nin hangi adımda kaldığı: 6 modem hiç cevap vermedi, 1 teklif geldi ama onay gelmedi */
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
/** Modemin onayını beklediğimiz teklif */
static bool read_offer(esp_netif_t* n, esp_netif_ip_info_t* ip) {
    OfferJob j = { static_cast<netif*>(esp_netif_get_netif_impl(n)), 0, 0 };
    if (!j.net || esp_netif_tcpip_exec(offer_job, &j) != ESP_OK || !j.ip || !j.server) return false;
    ip->ip.addr = j.ip;
    ip->gw.addr = j.server;
    ip->netmask.addr = (j.ip ^ j.server) & ESP_IP4TOADDR(255, 255, 255, 0) ? ESP_IP4TOADDR(255, 255, 0, 0) : ESP_IP4TOADDR(255, 255, 255, 0);
    return true;
}
/** Başarılıysa GOT_IP olayı DHCP'deki gibi gelir */
static bool set_address(esp_netif_t* n, const esp_netif_ip_info_t& ip) {
    esp_netif_dhcpc_stop(n);
    if (esp_netif_set_ip_info(n, &ip) == ESP_OK) { // ad sunucusunu da modem söylemedi: önce modem, olmazsa herkese açık olan
        esp_netif_dns_info_t dns = {};
        dns.ip.type = ESP_IPADDR_TYPE_V4;
        dns.ip.u_addr.ip4 = ip.gw;
        esp_netif_set_dns_info(n, ESP_NETIF_DNS_MAIN, &dns);
        dns.ip.u_addr.ip4.addr = ESP_IP4TOADDR(1, 1, 1, 1);
        esp_netif_set_dns_info(n, ESP_NETIF_DNS_BACKUP, &dns);
        return true;
    }
    esp_netif_dhcpc_start(n);
    return false;
}
/** old: aynı ağda daha önce alınmış ya da teklif edilmiş adres (yoksa 0) */
static bool own_address(esp_netif_t* n, const esp_netif_ip_info_t& old, const uint32_t* gateways, int count, int seed) {
    esp_netif_ip_info_t ip = old;
    if (!old.ip.addr) {
        ip.gw.addr = who_answers(n, gateways, count);
        if (!ip.gw.addr && heard_ip) ip.gw.addr = (heard_ip & ESP_IP4TOADDR(255, 255, 255, 0)) | ESP_IP4TOADDR(0, 0, 0, 1);
        if (!ip.gw.addr) return false;
        ip.netmask.addr = ESP_IP4TOADDR(255, 255, 255, 0);
    }
    if (!old.ip.addr || who_answers(n, &old.ip.addr, 1)) { // başka cihazda olmayan bir adres; hepsine cevap geliyorsa modem herkes adına cevaplıyordur
        for (int k = 0; k < 4; k++) {
            ip.ip.addr = (ip.gw.addr & ESP_IP4TOADDR(255, 255, 255, 0)) | static_cast<uint32_t>(200 + (seed + k * 13) % 50) << 24;
            if (!who_answers(n, &ip.ip.addr, 1)) break;
        }
    }
    return set_address(n, ip);
}

/** Modeme bağlanınca adres gelene kadar sık sık çağrılır. tried: DHCP dışı yol denendi; own: adresi kutu seçti */
struct AddressSearch { uint32_t offer_ms, restart_ms; bool tried, own; };
static void search_address(esp_netif_t* n, AddressSearch* s, uint32_t joined_for, esp_netif_ip_info_t* known, int seed) {
    auto* net = static_cast<netif*>(esp_netif_get_netif_impl(n));
    if (!net || s->own) return;
    if (net->input != listening_input) { real_input = net->input; net->input = listening_input; }
    if (read_offer(n, known)) {
        if (!s->offer_ms) s->offer_ms = joined_for + 1;
        if (joined_for > s->offer_ms + 2500) s->own = s->tried = set_address(n, *known);
        return;
    }
    s->offer_ms = 0;
    if (joined_for > 9000 && !s->tried) {
        s->tried = true;
        static constexpr uint32_t GATEWAYS[] = { ESP_IP4TOADDR(192, 168, 1, 1), ESP_IP4TOADDR(192, 168, 0, 1), ESP_IP4TOADDR(192, 168, 2, 1), ESP_IP4TOADDR(192, 168, 100, 1), ESP_IP4TOADDR(192, 168, 8, 1), ESP_IP4TOADDR(192, 168, 1, 254) };
        s->own = own_address(n, *known, GATEWAYS, sizeof(GATEWAYS) / sizeof(GATEWAYS[0]), seed);
    } else if (joined_for > s->restart_ms + 3000 && dhcp_step(n) == 6) { // lwIP araları giderek açar; zayıf ağda sık sor
        s->restart_ms = joined_for;
        esp_netif_dhcpc_stop(n);
        esp_netif_dhcpc_start(n);
    }
}
