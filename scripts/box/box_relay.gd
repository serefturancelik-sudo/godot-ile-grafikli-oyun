class_name BoxRelay
extends RefCounted
## Uzaktaki ESP32 kutusuna giden yol. Kutu da oyuncu da herkese açık bir MQTT sunucusuna bağlanır, kodla buluşurlar.
## WebSocketPeer ile aynı işlevleri verir, böylece BoxMatch aynı Wi-Fi'deki kutuyla aynı şekilde konuşur.
## Mesajların düzeni: esp32/main/Source/uzak.h.

static var servers: PackedStringArray = ["wss://broker.hivemq.com:8884/mqtt", "wss://broker.emqx.io:8084/mqtt"]

var _ws: WebSocketPeer = WebSocketPeer.new()
var _base: String
static var _id: int = randi_range(1, 0x7FFFFFFF)  ## kopup dönünce kutudaki yerimiz ve paramız kalsın
var _greeted: bool = false
var _ready: bool = false
var _hello: float = 0.0
var _last: int = 0
var _in: PackedByteArray
var _packets: Array[PackedByteArray] = []


## Kutunun uzaktan kodu da 0 ile başlar, ama aynı Wi-Fi kodlarından (0-65535) büyüktür.
static func is_far_code(room: String) -> bool:
	return room.length() == 6 and room.is_valid_int() and room.to_int() >= 65536 and room.to_int() < 100000


func open(server: String, room: String) -> int:
	_base = "nuksav/1/%s/" % room
	_ws.supported_protocols = ["mqtt"]
	return _ws.connect_to_url(server)


func poll() -> void:
	_ws.poll()
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	if not _greeted:
		_greeted = true
		_write(0x10, _text("MQTT") + PackedByteArray([4, 2, 0, 60]) + _text("nsw-%08x" % randi()))
	while _ws.get_available_packet_count() > 0:
		_in.append_array(_ws.get_packet())
	while _read():
		pass
	var now: int = Time.get_ticks_msec()
	if _ready and now - _last > 1000:  # oda ekranında da "buradayım" denir, yoksa kutu bizi çıkarır
		put_packet(PackedByteArray())


## Kutuyla konuşmaya hazır olunca açık sayılır
func get_ready_state() -> int:
	var s: int = _ws.get_ready_state()
	return WebSocketPeer.STATE_CONNECTING if s == WebSocketPeer.STATE_OPEN and not _ready else s


func get_available_packet_count() -> int:
	return _packets.size()


func get_packet() -> PackedByteArray:
	return _packets.pop_front()


func put_packet(data: PackedByteArray) -> int:
	_last = Time.get_ticks_msec()
	var id: PackedByteArray = PackedByteArray([_id >> 24 & 255, _id >> 16 & 255, _id >> 8 & 255, _id & 255])
	return _write(0x30, _text(_base + "k") + id + data)


func close() -> void:
	if _ready:
		put_packet(PackedByteArray([0x4C]))  # kutu yerimizi hemen boşaltsın
	_ws.close()


func _text(s: String) -> PackedByteArray:
	var b: PackedByteArray = s.to_ascii_buffer()
	return PackedByteArray([0, b.size()]) + b


## Gönderilen her paket 127 bayttan kısadır, uzunluk tek bayta sığar
func _write(kind: int, body: PackedByteArray) -> int:
	return _ws.send(PackedByteArray([kind, body.size()]) + body)


## Gelen baytlardan bir MQTT paketi ayırır. Paketler WebSocket mesajlarına bölünmüş ya da birleşmiş gelebilir.
func _read() -> bool:
	var size: int = 0
	var at: int = 1
	while true:
		if at >= _in.size():
			return false
		size |= (_in[at] & 127) << 7 * (at - 1)
		at += 1
		if _in[at - 1] < 128:
			break
		if at > 4:
			_ws.close()
			_in.clear()
			return false
	if _in.size() < at + size:
		return false
	var kind: int = _in[0] >> 4
	var body: PackedByteArray = _in.slice(at, at + size)
	_in = _in.slice(at + size)
	if kind == 2 and size == 2:
		if body[1] != 0:
			_ws.close()
			return false
		_write(0x82, PackedByteArray([0, 1]) + _text(_base + "%08x" % _id) + PackedByteArray([0]))
	elif kind == 9:
		_ready = true
		_last = 0
	elif kind == 3 and size > 2:
		var skip: int = 2 + (body[0] << 8 | body[1])
		if size > skip:
			_packets.append(body.slice(skip))
			if _packets.size() > 4:  # telefon takıldıysa eski durumlar atlanır
				_packets.pop_front()
	return true
