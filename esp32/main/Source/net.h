// Oda sunucusu: aynı Wi-Fi'deki tarayıcılara oyun sayfasını verir (HTTP) ve maçı onlarla paylaşır (WebSocket).
#pragma once
#include "game.h"

struct Net;
#ifdef HD
struct NetFile { const uint8_t* data; uint32_t size; };
/** Dosyalar flaşta durur: page sıkıştırılmış oyun sayfası, assets resimler (veri.bin) */
Net* net_open(Game* game, NetFile page, NetFile assets);
/** Dosya gönderiliyor mu: öyleyse net_poll daha sık çağrılmalı */
bool net_busy(const Net* net);
#else
/** page: SD karttaki sıkıştırılmış oyun sayfası. Açılamazsa nullptr. */
Net* net_open(Game* game, const char* page);
#endif
/** Her karede çağrılır, beklemez */
void net_poll(Net* net, uint32_t now_ms);
void net_close(Net* net);
