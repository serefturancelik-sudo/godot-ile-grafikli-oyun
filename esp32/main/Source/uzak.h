// Uzaktaki oyuncular: kutu, herkese açık bir MQTT sunucusuna kendisi bağlanır (modemde ayar gerekmez). Oyuncu aynı kodla
// oraya gelir. Yalnız oyunun durumu gider, kişisel bilgi gitmez. net.cpp içinden eklenir; beklemez, ayrı görev açmaz.
//   nuksav/1/<kod>/k          oyuncudan kutuya: 4 bayt oyuncu kimliği + INPUT_SIZE bayt (boş: buradayım, 'L': çıktım)
//   nuksav/1/<kod>/<kimlik>   kutudan oyuncuya: game_snapshot, oda doluysa tek bayt 0x53
#pragma once
#include <fcntl.h>
#include <netdb.h>
#ifdef ESP_PLATFORM
#include <esp_random.h>
#include <lwip/dns.h>
#include <lwip/tcpip.h>
#endif

enum { TOPIC = 17, FAR_SEND_MS = 80 }; // TOPIC: "nuksav/1/081234/k" uzunluğu
enum FarStep : uint8_t { REST, NAME, CONNECT, HELLO, READY };
static const char* const RELAYS[] = { "broker.hivemq.com", "broker.emqx.io" };

struct Far { uint32_t id, seen, sent; int8_t player; };
struct Relay {
    int fd;
    FarStep step;
    uint8_t server, in_len;
    uint16_t out_pos, out_len;
    uint32_t next, heard, pinged;
    Far far[MAX_REMOTE];
    uint8_t in[48], out[SNAPSHOT_MAX + 48];
};
static uint32_t far_code; // kutu kapanana kadar aynı kalır: oda yeniden açılınca arkadaş aynı kodla döner

// ---- Ad sorma: lwIP'nin beklemeyen sorgusu; cevap kendi görevinden gelir ----
static volatile uint32_t found_ip; // 0: bekleniyor, 1: bulunamadı
#ifdef ESP_PLATFORM
static void found(const char*, const ip_addr_t* ip, void*) { found_ip = ip ? ip_2_ip4(ip)->addr : 1; }
static void ask_name(const char* name) {
    found_ip = 0;
    if (tcpip_callback([](void* n) {
        ip_addr_t ip;
        const err_t e = dns_gethostbyname(static_cast<const char*>(n), &ip, found, nullptr);
        if (e == ERR_OK) found(nullptr, &ip, nullptr);
        else if (e != ERR_INPROGRESS) found_ip = 1;
    }, const_cast<char*>(name)) != ERR_OK) found_ip = 1;
}
#else
static void ask_name(const char*) { // bilgisayardaki denemede sunucunun adresi dışarıdan verilir
    const char* ip = getenv("NS_RELAY");
    found_ip = ip ? inet_addr(ip) : 1;
}
#endif

static void far_leave(Net* n, Far* f) {
    if (f->id && f->player >= 0) game_leave(n->game, f->player);
    memset(f, 0, sizeof(*f));
    f->player = -1;
}
static void far_rest(Net* n, Relay* r, uint32_t now) {
    if (r->fd >= 0) net_shut(r->fd);
    if (r->step != READY) r->server ^= 1; // bu sunucuya ulaşılamadı, ötekini dene
    r->fd = -1;
    r->step = REST;
    r->next = now + 3000;
    r->in_len = r->out_len = r->out_pos = 0;
    game_set_far_code(n->game, "");
}

/** Konu başlığını yazar, sonunu (id 0 ise 'k') ekler; uzunluğunu döndürür */
static int topic(uint8_t* out, uint32_t id) {
    char t[28];
    const int len = id ? snprintf(t, sizeof(t), "nuksav/1/%06u/%08x", (unsigned)far_code, (unsigned)id) : snprintf(t, sizeof(t), "nuksav/1/%06u/k", (unsigned)far_code);
    out[0] = 0;
    out[1] = (uint8_t)len;
    memcpy(out + 2, t, len);
    return len + 2;
}
static bool far_flush(Relay* r) {
    while (r->out_pos < r->out_len) {
        const int sent = send(r->fd, r->out + r->out_pos, r->out_len - r->out_pos, MSG_DONTWAIT | MSG_NOSIGNAL);
        if (sent <= 0) return try_later(sent);
        r->out_pos += sent;
    }
    r->out_pos = r->out_len = 0;
    return true;
}
static bool publish(Relay* r, Net* n, const Far& f) {
    uint8_t* body = r->out + 3;
    const int head = topic(body, f.id);
    int size = 1;
    if (f.player < 0) body[head] = 0x53; else size = game_snapshot(n->game, f.player, body + head);
    size += head;
    r->out[0] = 0x30;
    r->out[1] = (uint8_t)(size & 127) | 128; // uzunluk hep iki bayt yazılır
    r->out[2] = (uint8_t)(size >> 7);
    r->out_len = size + 3;
    return far_flush(r);
}

static void far_message(Net* n, Relay* r, const uint8_t* data, int size, uint32_t now) {
    uint32_t id;
    if (size < 4) return;
    memcpy(&id, data, 4);
    id = ntohl(id);
    if (!id) return;
    Far *f = nullptr, *spot = nullptr;
    for (Far& k : r->far) { if (k.id == id) f = &k; else if (!k.id) spot = &k; }
    if (size == 5 && data[4] == 'L') { if (f) far_leave(n, f); return; }
    if (!f) {
        if (!spot) return;
        f = spot;
        f->id = id;
        f->player = game_join(n->game);
    }
    f->seen = now;
    if (size > 4 && f->player >= 0) game_input(n->game, f->player, data + 4, size - 4);
}

static bool far_read(Net* n, Relay* r, uint32_t now) {
    while (true) {
        int want = r->in_len < 2 ? 2 : 2 + r->in[1];
        if (r->in_len >= 2 && want > (int)sizeof(r->in)) return false; // bizim paketimiz değil
        if (r->in_len >= 2 && r->in_len == want) {
            r->in_len = 0;
            const int kind = r->in[0] >> 4;
            if (kind == 2 && r->step == HELLO) { // bağlandı: kutuya gelen konuya abone ol
                if (want != 4 || r->in[3]) return false;
                r->out[0] = 0x82;
                r->out[2] = 0; r->out[3] = 1;
                const int len = topic(r->out + 4, 0);
                r->out[4 + len] = 0;
                r->out[1] = (uint8_t)(len + 3);
                r->out_len = len + 5;
            } else if (kind == 9 && r->step == HELLO) {
                if (r->in[want - 1] > 2) return false;
                r->step = READY;
                char code[8];
                snprintf(code, sizeof(code), "%06u", (unsigned)far_code);
                game_set_far_code(n->game, code);
            } else if (kind == 3 && r->in[3] == TOPIC && want >= 4 + TOPIC) far_message(n, r, r->in + 4 + TOPIC, want - 4 - TOPIC, now);
            continue;
        }
        const int got = recv(r->fd, r->in + r->in_len, want - r->in_len, MSG_DONTWAIT);
        if (got <= 0) return got < 0 && (errno == EAGAIN || errno == EWOULDBLOCK);
        r->in_len += got;
        r->heard = now;
    }
}

static bool far_connect(Relay* r) {
    sockaddr_in a {};
    a.sin_family = AF_INET;
    a.sin_port = htons(1883);
    a.sin_addr.s_addr = found_ip;
    r->fd = socket(AF_INET, SOCK_STREAM, 0);
    if (r->fd < 0) return false;
    const int yes = 1;
    setsockopt(r->fd, IPPROTO_TCP, TCP_NODELAY, &yes, sizeof(yes));
    fcntl(r->fd, F_SETFL, O_NONBLOCK);
    return connect(r->fd, reinterpret_cast<sockaddr*>(&a), sizeof(a)) == 0 || errno == EINPROGRESS;
}
/** 1: bağlandı, 0: bekleniyor, -1: olmadı */
static int far_connected(int fd) {
    fd_set set;
    FD_ZERO(&set);
    FD_SET(fd, &set);
    timeval none {};
    if (net_select(fd + 1, nullptr, &set, nullptr, &none) <= 0) return 0;
    int error = 0;
    socklen_t len = sizeof(error);
    return getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &len) == 0 && error == 0 ? 1 : -1;
}
static void far_hello(Relay* r) { // MQTT 3.1.1 CONNECT, 60 sn canlı tutma, rastgele kimlik
    static const uint8_t HEAD[] = { 0x10, 24, 0, 4, 'M', 'Q', 'T', 'T', 4, 2, 0, 60, 0, 12 };
    memcpy(r->out, HEAD, sizeof(HEAD));
    char name[16];
    snprintf(name, sizeof(name), "nsk-%08x", (unsigned)far_random());
    memcpy(r->out + sizeof(HEAD), name, 12);
    r->out_len = sizeof(HEAD) + 12;
}

static void far_open(Relay* r) {
    memset(r, 0, sizeof(*r));
    r->fd = -1;
    for (Far& f : r->far) f.player = -1;
    if (!far_code) far_code = 65536 + far_random() % (100000 - 65536); // 0 ile başlar, yerel kodlardan (0-65535) büyüktür
}
static void far_close(Net* n, Relay* r) {
    for (Far& f : r->far) far_leave(n, &f);
    far_rest(n, r, 0);
}

static void far_poll(Net* n, Relay* r, uint32_t now) {
    for (Far& f : r->far) if (f.id && now - f.seen > TIMEOUT_MS) far_leave(n, &f);
    if (r->step == REST) {
        if ((int32_t)(now - r->next) < 0) return;
        ask_name(RELAYS[r->server]);
        r->step = NAME;
        r->heard = now;
        return;
    }
    bool ok = true;
    if (r->step == NAME) {
        if (found_ip > 1) { ok = far_connect(r); r->step = CONNECT; }
        else ok = found_ip == 0;
    } else if (r->step == CONNECT) {
        const int c = far_connected(r->fd);
        ok = c >= 0;
        if (c > 0) { far_hello(r); r->step = HELLO; r->heard = now; }
    } else {
        ok = far_read(n, r, now) && far_flush(r);
        if (r->step == READY) for (Far& f : r->far) {
            if (!ok || r->out_len) break; // hat dolu: eski durum beklemez, sıradaki karede yenisi gider
            if (f.id && now - f.sent >= FAR_SEND_MS) { f.sent = now; ok = publish(r, n, f); }
        }
        if (ok && r->step == READY && !r->out_len && now - r->pinged > 15000) { r->pinged = now; r->out[0] = 0xC0; r->out[1] = 0; r->out_len = 2; ok = far_flush(r); }
    }
    if (!ok || now - r->heard > (r->step == READY ? 40000u : 10000u)) far_rest(n, r, now);
}
