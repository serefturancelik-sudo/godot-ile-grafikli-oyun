#!/bin/bash
# Çok oyunculu testi: yerel eşleştirme sunucusu + iki ayrı oyun (kurucu ve konuk).
# Kullanım: npm i peer && tests/ag_testi.sh          doğrudan bağlantı
#           tests/ag_testi.sh araci                      modem engelli: oyun aracı sunucudan akar (mosquitto gerekir)
cd "$(dirname "$0")/.."
npx --no-install peerjs --host 127.0.0.1 --port 9123 --path / > /dev/null 2>&1 &
SUNUCU=$!
sleep 2
export NUKE_SIGNAL=ws://127.0.0.1:9123/peerjs NUKE_RELAY=ws://127.0.0.1:9001
if [ "$1" = araci ]; then
	mosquitto -c esp32/testler/mqtt.conf > /dev/null 2>&1 &
	ARACI=$!
	export NUKE_ONLY_RELAY=1
fi
godot --headless --path . res://tests/test_rules.tscn -- host &
KURUCU=$!
timeout 170 godot --headless --path . res://tests/test_rules.tscn -- client | sed 's/^/          konuk: /'
wait $KURUCU
kill $SUNUCU $ARACI
