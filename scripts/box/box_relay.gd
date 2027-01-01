class_name BoxRelay
extends RefCounted
## Uzaktaki ESP32 kutusuna giden yol. Kutu da oyuncu da herkese açık bir MQTT sunucusuna bağlanır, kodla buluşurlar.
## Kutunun hangi sunucuda olduğu bilinmez: hepsine birden sorulur, cevap hangisinden gelirse orada kalınır.
## WebSocketPeer ile aynı işlevleri verir, böylece BoxMatch aynı Wi-Fi'deki kutuyla aynı şekilde konuşur.
## Mesajların düzeni: esp32/main/Source/uzak.h.

static var servers: PackedStringArray = ["wss://broker.hivemq.com:8884/mqtt", "wss://broker.emqx.io:8084/mqtt"]
static var _id: int = randi_range(1, 0x7FFFFFFF)  ## kopup dönünce kutudaki yerimiz ve paramız kalsın

var _base: String
var _links: Array[RoomLink] = []
var _home: RoomLink  ## kutunun cevap verdiği sunucu
var _asked: float = 0.0
var _clock: int = Time.get_ticks_msec()
var _packets: Array[PackedByteArray] = []


## Kutunun uzaktan kodu da 0 ile başlar, ama aynı Wi-Fi kodlarından (0-65535) büyüktür.
static func is_far_code(room: String) -> bool:
	return room.length() == 6 and room.is_valid_int() and room.to_int() >= 65536 and room.to_int() < 100000


func open(room: String) -> int:
	_base = "nuksav/1/%s/" % room
	for s: String in servers:
		_links.append(RoomLink.new(s, _base + "%08x" % _id))
	return OK


func poll() -> void:
	var now: int = Time.get_ticks_msec()
	var delta: float = minf((now - _clock) / 1000.0, 0.25)
	_clock = now
	for l: RoomLink in _links:
		l.poll(delta)
		if not l.messages.is_empty() and _home == null:
			_home = l
		if l == _home:
			_packets.append_array(l.messages)
		l.messages.clear()
	while _packets.size() > 4:  # telefon takıldıysa eski durumlar atlanır
		_packets.pop_front()
	_asked -= delta
	if _asked <= 0.0:  # oda ekranında da "buradayım" denir, yoksa kutu bizi çıkarır
		put_packet(PackedByteArray())


## Kutu cevap verince açık sayılır
func get_ready_state() -> int:
	return WebSocketPeer.STATE_OPEN if _home else WebSocketPeer.STATE_CONNECTING


func get_available_packet_count() -> int:
	return _packets.size()


func get_packet() -> PackedByteArray:
	return _packets.pop_front()


func put_packet(data: PackedByteArray) -> int:
	_asked = 1.0
	var id: PackedByteArray = PackedByteArray([_id >> 24 & 255, _id >> 16 & 255, _id >> 8 & 255, _id & 255])
	for l: RoomLink in _links:
		if _home == null or l == _home:
			l.publish(_base + "k", id + data)
	return OK


func close() -> void:
	put_packet(PackedByteArray([0x4C]))  # kutu yerimizi hemen boşaltsın
	for l: RoomLink in _links:
		l.close()
