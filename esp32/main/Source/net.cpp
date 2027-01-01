// Ayrı görev ve kütüphane kullanmaz: oyun döngüsünden çağrılan, beklemeyen küçük bir sunucudur (RAM az).
#include "net.h"

#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#ifdef ESP_PLATFORM
#include <esp_netif.h>
#include <esp_random.h>
#include <lwip/sockets.h>
#define net_select lwip_select
#define net_shut(fd) lwip_close(fd)
#else
#include <sys/select.h>
#include <time.h>
#include <unistd.h>
#define net_select select
#define net_shut(fd) ::close(fd)
#endif
#ifndef MSG_NOSIGNAL
#define MSG_NOSIGNAL 0
#endif

enum : uint32_t { PART = 128 * 1024 };
enum { MAX_CONN = 6, SEND_MS = 66, TIMEOUT_MS = 6000 };
enum Mode : uint8_t { FREE, REQUEST, REPLY, SOCKET };

struct Conn {
    int fd;
    Mode mode;
    int8_t player;
    uint8_t line_len, in_len;
    uint16_t out_pos, out_len;
    uint32_t last_seen, last_sent;
    char line[80];     // istek satırı; uzun satırların sonu atılır
    char key[28];      // Sec-WebSocket-Key
    uint8_t in[24];    // gelen WebSocket paketi
    uint8_t out[SNAPSHOT_MAX + 8];
#ifdef HD
    NetFile file; // kalan kısım
    int part; // istenen resim parçası + 1
    int8_t want; // 1: sayfa, 2: WebAssembly, 3: düz JavaScript
#else
    FILE* file;
    bool wants_page;
#endif
};
#ifdef HD
struct Relay;
#endif
struct Net {
    Game* game;
#ifdef HD
    NetFile page, assets;
#else
    const char* page;
#endif
    int listener;
    int port;
    uint32_t next_address;
#ifdef HD
    Relay* relay; // uzaktaki oyuncular (uzak.h); kutunun kendi ağında internet yoktur, açılmaz
#endif
    Conn conns[MAX_CONN];
};

// ---- SHA-1 ve Base64: WebSocket el sıkışması için --------------------------------------------
static uint32_t rol(uint32_t v, int n) { return (v << n) | (v >> (32 - n)); }

static void sha1_60(const uint8_t* text, uint8_t* out) { // yalnız 60 baytlık metin (24 anahtar + 36 sabit)
    uint32_t h[5] = { 0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0 };
    uint8_t data[128] = {};
    memcpy(data, text, 60);
    data[60] = 0x80;
    data[126] = 480 >> 8;
    data[127] = 480 & 255;
    for (int block = 0; block < 2; block++) {
        uint32_t w[16], a = h[0], b = h[1], c = h[2], d = h[3], e = h[4];
        for (int i = 0; i < 16; i++) { const uint8_t* p = data + block * 64 + i * 4; w[i] = (uint32_t)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }
        for (int i = 0; i < 80; i++) {
            if (i > 15) w[i & 15] = rol(w[(i + 13) & 15] ^ w[(i + 8) & 15] ^ w[(i + 2) & 15] ^ w[i & 15], 1);
            uint32_t f, k;
            if (i < 20) { f = (b & c) | (~b & d); k = 0x5A827999; }
            else if (i < 40) { f = b ^ c ^ d; k = 0x6ED9EBA1; }
            else if (i < 60) { f = (b & c) | (b & d) | (c & d); k = 0x8F1BBCDC; }
            else { f = b ^ c ^ d; k = 0xCA62C1D6; }
            const uint32_t t = rol(a, 5) + f + e + k + w[i & 15];
            e = d; d = c; c = rol(b, 30); b = a; a = t;
        }
        h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e;
    }
    for (int i = 0; i < 20; i++) out[i] = (uint8_t)(h[i / 4] >> (24 - i % 4 * 8));
}

static void base64_20(const uint8_t* in, char* out) { // 20 bayt -> 28 harf
    static const char* const LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    for (int i = 0; i < 21; i += 3) {
        const uint32_t v = (uint32_t)in[i] << 16 | in[i + 1] << 8 | (i + 2 < 20 ? in[i + 2] : 0);
        for (int k = 0; k < 4; k++) *out++ = LETTERS[(v >> (18 - k * 6)) & 63];
    }
    out[-1] = '=';
    *out = 0;
}

// ---- Bağlantılar ------------------------------------------------------------------------------
static void drop(Net* n, Conn* c) {
    if (c->mode == FREE) return;
    if (c->player >= 0) game_leave(n->game, c->player);
#ifndef HD
    if (c->file) fclose(c->file);
#endif
    net_shut(c->fd);
    memset(c, 0, sizeof(*c));
    c->player = -1;
}

static bool readable(int fd) {
    fd_set set;
    FD_ZERO(&set);
    FD_SET(fd, &set);
    timeval none {};
    return net_select(fd + 1, &set, nullptr, nullptr, &none) > 0;
}

/** Gönderilemedi ama bağlantı duruyor: kart belleği dolunca ENOMEM gelir, az sonra yeniden denenir */
static bool try_later(int sent) {
    return sent == 0 || errno == EAGAIN || errno == EWOULDBLOCK || errno == ENOMEM || errno == ENOBUFS;
}

/** Bekleyen baytları gönderir. Bağlantı koptuysa false. */
static bool flush(Conn* c) {
    while (c->out_pos < c->out_len) {
        const int sent = send(c->fd, c->out + c->out_pos, c->out_len - c->out_pos, MSG_DONTWAIT | MSG_NOSIGNAL);
        if (sent <= 0) return try_later(sent);
        c->out_pos += sent;
    }
    c->out_pos = c->out_len = 0;
    return true;
}

static void put_text(Conn* c, const char* text) {
    const size_t len = strlen(text);
    if (c->out_len + len <= sizeof(c->out)) { memcpy(c->out + c->out_len, text, len); c->out_len += len; }
}

static bool starts(const char* line, const char* prefix) { // büyük küçük harf ayırmaz, prefix küçük yazılır
    for (; *prefix; line++, prefix++) if ((*line >= 'A' && *line <= 'Z' ? *line + 32 : *line) != *prefix) return false;
    return true;
}

/** Başlıklar bitti: sayfayı veya WebSocket'i başlat */
static void answer(Net* n, Conn* c) {
    if (strlen(c->key) == 24) {
        uint8_t text[61], hash[20];
        char accept[30];
        memcpy(text, c->key, 24);
        memcpy(text + 24, "258EAFA5-E914-47DA-95CA-C5AB0DC85B11", 37);
        sha1_60(text, hash);
        base64_20(hash, accept);
        put_text(c, "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ");
        put_text(c, accept);
        put_text(c, "\r\n\r\n");
        c->mode = SOCKET;
        c->player = game_join(n->game);
        if (c->player < 0) { const char full[] = { (char)0x82, 1, 0x53, 0 }; put_text(c, full); } // oda dolu
        return;
    }
    c->mode = REPLY;
#ifdef HD
    // Resimler 128 KB'lık parçalarla istenir: Wi-Fi kopunca yalnız o parça yeniden iner
    const uint32_t from = c->part > 0 ? (uint32_t)(c->part - 1) * PART : 0;
    if (c->part > 0 && c->part < 1000 && from < n->assets.size) {
        c->file = { n->assets.data + from, n->assets.size - from < PART ? n->assets.size - from : PART };
        // adresi içeriğe göre değişir, tarayıcı bir kez indirip saklayabilir
        put_text(c, "HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nCache-Control: max-age=31536000, immutable\r\nConnection: close\r\nContent-Length: ");
        char size[16]; snprintf(size, sizeof(size), "%u\r\n\r\n", (unsigned)c->file.size); put_text(c, size);
        return;
    }
    if (c->want) {
        // Sayfa dosyası: resimlerin boyu, 3 parçanın boyu (uint32), sonra gzip'li sayfa, wasm ve js art arda
        uint32_t sizes[4], at = sizeof(sizes);
        memcpy(sizes, n->page.data, sizeof(sizes));
        for (int i = 1; i < c->want; i++) at += sizes[i];
        c->file = { n->page.data + at, sizes[c->want] };
        put_text(c, "HTTP/1.1 200 OK\r\nContent-Type: ");
        put_text(c, c->want == 1 ? "text/html; charset=utf-8" : "application/octet-stream");
        put_text(c, "\r\nContent-Encoding: gzip\r\nCache-Control: no-store\r\nConnection: close\r\nContent-Length: ");
        char size[16]; snprintf(size, sizeof(size), "%u\r\n\r\n", (unsigned)c->file.size); put_text(c, size);
        return;
    }
    const bool found = false;
#else
    if (c->wants_page) c->file = fopen(n->page, "rb");
    const bool found = c->file != nullptr;
#endif
    put_text(c, found ? "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Encoding: gzip\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
                        : "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
}

static bool read_request(Net* n, Conn* c) {
    char buffer[128];
    while (c->mode == REQUEST) {
        // WebSocket'in ilk paketi istekle birlikte gelmez: tarayıcı önce cevabı bekler
        const int got = recv(c->fd, buffer, sizeof(buffer), MSG_DONTWAIT);
        if (got <= 0) return got < 0 && (errno == EAGAIN || errno == EWOULDBLOCK);
        for (int i = 0; i < got && c->mode == REQUEST; i++) {
            if (buffer[i] == '\n') {
                c->line[c->line_len] = 0;
                if (c->line_len == 0) { answer(n, c); break; }
#ifdef HD
                if (starts(c->line, "get / ")) c->want = 1;
                if (starts(c->line, "get /oyun.wasm")) c->want = 2;
                if (starts(c->line, "get /oyun.js")) c->want = 3;
                if (starts(c->line, "get /veri.bin?")) { const char* dot = strchr(c->line, '.'); dot = dot ? strchr(dot + 1, '.') : nullptr; c->part = dot ? atoi(dot + 1) + 1 : 0; }
#else
                if (starts(c->line, "get / ")) c->wants_page = true;
#endif
                if (starts(c->line, "sec-websocket-key: ")) { strncpy(c->key, c->line + 19, sizeof(c->key) - 1); }
                c->line_len = 0;
            } else if (buffer[i] != '\r' && c->line_len < sizeof(c->line) - 1) c->line[c->line_len++] = buffer[i];
        }
    }
    return true;
}

#ifdef HD
static bool send_page(Conn* c) {
    if (!flush(c)) return false;
    if (c->out_len) return true;
    while (c->file.size) {
        const int sent = send(c->fd, c->file.data, c->file.size < 4096 ? c->file.size : 4096, MSG_DONTWAIT | MSG_NOSIGNAL);
        if (sent <= 0) return try_later(sent);
        c->file.data += sent;
        c->file.size -= sent;
    }
    return false; // bitti
}
bool net_busy(const Net* n) {
    if (n) for (const Conn& c : n->conns) if (c.mode == REPLY || c.mode == REQUEST) return true;
    return false;
}
#else
static bool send_page(Conn* c) {
    for (int i = 0; i < 12; i++) {
        if (!flush(c)) return false;
        if (c->out_len) return true; // karşı taraf dolu, sonraki karede sürer
        if (!c->file) return false;  // bitti
        const size_t got = fread(c->out, 1, sizeof(c->out), c->file);
        if (got == 0) return false;
        c->out_len = got;
    }
    return true;
}

#endif

static bool read_socket(Net* n, Conn* c, uint32_t now) {
    while (true) {
        // Paket: 2 bayt başlık + 4 bayt maske + içerik. İstemci yalnız kısa paket yollar.
        const int want = c->in_len < 2 ? 2 : 6 + (c->in[1] & 127);
        if (c->in_len >= 2 && (!(c->in[1] & 128) || want > (int)sizeof(c->in))) return false;
        if (c->in_len >= 2 && c->in_len == want) {
            uint8_t* data = c->in + 6;
            const int size = want - 6, op = c->in[0] & 15;
            for (int i = 0; i < size; i++) data[i] ^= c->in[2 + (i & 3)];
            c->in_len = 0;
            if (op == 8) return false;
            if (op == 2 && c->player >= 0) { game_input(n->game, c->player, data, size); c->last_seen = now; }
            continue;
        }
        const int got = recv(c->fd, c->in + c->in_len, want - c->in_len, MSG_DONTWAIT);
        if (got <= 0) return got < 0 && (errno == EAGAIN || errno == EWOULDBLOCK);
        c->in_len += got;
    }
}

static bool serve_socket(Net* n, Conn* c, uint32_t now) {
    if (!read_socket(n, c, now) || !flush(c)) return false;
    if (c->out_len == 0 && c->player >= 0 && now - c->last_sent >= SEND_MS) {
        c->last_sent = now;
        const int size = game_snapshot(n->game, c->player, c->out + 4);
        c->out[0] = 0x82; // ikili paket
        if (size < 126) { c->out[2] = 0x82; c->out[3] = size; c->out_pos = 2; }
        else { c->out[1] = 126; c->out[2] = size >> 8; c->out[3] = size & 255; }
        c->out_len = size + 4;
        return flush(c);
    }
    return true;
}

/** Kutunun ağdaki adresi. ESP32 ağ kartına sorar (lwIP, UDP soketinin kendi adresini vermez); bilgisayar, paket göndermeden dışarı giden yola bakar. */
static void update_address(Net* n) {
#if defined(HD) && !defined(HD_KUCUK)
    if (game_own_wifi()) { game_set_address(n->game, "192.168.4.1"); return; } // kutunun kendi ağındaki sabit adresi
#endif
    char text[28] = "";
    uint32_t ip = 0;
#ifdef ESP_PLATFORM
    esp_netif_ip_info_t info {};
    esp_netif_t* card = esp_netif_get_default_netif();
    if (card && esp_netif_get_ip_info(card, &info) == ESP_OK) ip = ntohl(info.ip.addr);
#else
    const int fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd >= 0) {
        sockaddr_in a {};
        socklen_t len = sizeof(a);
        a.sin_family = AF_INET;
        a.sin_port = htons(53);
        a.sin_addr.s_addr = htonl(0x08080808);
        if (connect(fd, reinterpret_cast<sockaddr*>(&a), sizeof(a)) == 0 && getsockname(fd, reinterpret_cast<sockaddr*>(&a), &len) == 0) ip = ntohl(a.sin_addr.s_addr);
        net_shut(fd);
    }
#endif
    if (ip != 0) snprintf(text, sizeof(text), n->port == 80 ? "%d.%d.%d.%d" : "%d.%d.%d.%d:%d", (int)(ip >> 24), (int)(ip >> 16 & 255), (int)(ip >> 8 & 255), (int)(ip & 255), n->port);
    game_set_address(n->game, text);
}


#ifdef HD
static uint32_t far_random() {
#ifdef ESP_PLATFORM
    return esp_random();
#else
    static bool ready;
    if (!ready) { ready = true; srandom((unsigned)time(nullptr) ^ (unsigned)getpid()); }
    return (uint32_t)random();
#endif
}
#include "uzak.h"
#endif

static int listen_on(int port) {
    const int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return -1;
    const int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
    sockaddr_in a {};
    a.sin_family = AF_INET;
    a.sin_port = htons(port);
    if (bind(fd, reinterpret_cast<sockaddr*>(&a), sizeof(a)) == 0 && listen(fd, 3) == 0) return fd;
    net_shut(fd);
    return -1;
}

#ifdef HD
Net* net_open(Game* game, NetFile page, NetFile assets) {
#else
Net* net_open(Game* game, const char* page) {
#endif
    auto* n = static_cast<Net*>(calloc(1, sizeof(Net)));
    if (!n) return nullptr;
    n->game = game;
    n->page = page;
#ifdef HD
    n->assets = assets;
    memcpy(&n->assets.size, page.data, sizeof(uint32_t)); // kart bütün bölümü verir, dosyanın gerçek boyu sayfada yazar
#endif
    for (Conn& c : n->conns) c.player = -1;
    n->port = 80;
    n->listener = listen_on(80);
    if (n->listener < 0) { n->port = 8080; n->listener = listen_on(8080); } // 80'i başka uygulama tutuyor olabilir
    if (n->listener < 0) { free(n); return nullptr; }
    update_address(n);
#ifdef HD
#ifdef HD_KUCUK
    const bool internet = true;
#else
    const bool internet = !game_own_wifi();
#endif
    n->relay = internet ? static_cast<Relay*>(malloc(sizeof(Relay))) : nullptr;
    if (n->relay) far_open(n->relay);
#endif
    return n;
}

void net_poll(Net* n, uint32_t now) {
    if ((int32_t)(now - n->next_address) >= 0) { n->next_address = now + 2000; update_address(n); }
    if (readable(n->listener)) {
        const int fd = accept(n->listener, nullptr, nullptr);
        Conn* spot = nullptr;
        for (Conn& c : n->conns) if (c.mode == FREE) spot = &c;
        if (fd >= 0 && spot) {
            const int yes = 1;
            setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &yes, sizeof(yes));
            spot->fd = fd;
            spot->mode = REQUEST;
            spot->last_seen = now;
        } else if (fd >= 0) net_shut(fd);
    }
    for (Conn& c : n->conns) {
        bool ok = true;
        if (c.mode == REQUEST) ok = read_request(n, &c);
        else if (c.mode == REPLY) {
#ifdef HD
            const uint32_t before = c.file.size + c.out_len - c.out_pos; ok = send_page(&c); if (c.file.size + c.out_len - c.out_pos != before) c.last_seen = now;
#else
            const int before = c.out_pos; ok = send_page(&c); if (c.out_pos != before) c.last_seen = now;
#endif
        }
        else if (c.mode == SOCKET) ok = serve_socket(n, &c, now);
        if (!ok || now - c.last_seen > TIMEOUT_MS) drop(n, &c);
    }
#ifdef HD
    if (n->relay) far_poll(n, n->relay, now);
#endif
}

void net_close(Net* n) {
    if (!n) return;
    for (Conn& c : n->conns) drop(n, &c);
#ifdef HD
    if (n->relay) { far_close(n, n->relay); free(n->relay); }
#endif
    net_shut(n->listener);
    free(n);
}
