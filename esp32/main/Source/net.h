// Oda sunucusu: aynı Wi-Fi'deki tarayıcılara oyun sayfasını verir (HTTP) ve maçı onlarla paylaşır (WebSocket).
#pragma once
#include "game.h"

struct Net;
/** page: SD karttaki sıkıştırılmış oyun sayfası. Açılamazsa nullptr. */
Net* net_open(Game* game, const char* page);
/** Her karede çağrılır, beklemez */
void net_poll(Net* net, uint32_t now_ms);
void net_close(Net* net);
