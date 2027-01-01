class_name RoomLink
extends RefCounted
## Bir MQTT aracı sunucusuna bağlantı: konuya yazar, abone olduğu konudan gelenleri biriktirir, koparsa yeniden bağlanır.

var url: String
var topic: String  ## dinlenen konu
var ready: bool = false
var messages: Array[PackedByteArray] = []
var _ws: WebSocketPeer
var _greeted: bool = false
var _in: PackedByteArray
var _wait: float = 0.0
var _age: float = 0.0
var _ping: float = 0.0


func _init(p_url: String, p_topic: String) -> void:
	url = p_url
	topic = p_topic


func poll(delta: float) -> void:
	if _ws == null:
		_wait -= delta
		if _wait <= 0.0:
			_open()
		return
	_ws.poll()
	_age += delta
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _greeted:
				_greeted = true
				_write(0x10, _text("MQTT") + PackedByteArray([4, 2, 0, 60]) + _text("nso-%08x%04x" % [randi(), randi() & 0xFFFF]))
			while _ws.get_available_packet_count() > 0:
				_in.append_array(_ws.get_packet())
				_age = 0.0
			while _ws and _read():
				pass
			_ping -= delta
			if ready and _ping <= 0.0:
				_ping = 15.0
				_write(0xC0, PackedByteArray())
			if _age > (40.0 if ready else 12.0):  # ses çıkmıyor: bağlantı ölmüş
				_drop()
		WebSocketPeer.STATE_CLOSED:
			_drop()
		_:
			if _age > 12.0:
				_drop()


func publish(to: String, data: PackedByteArray) -> bool:
	return ready and _write(0x30, _text(to) + data) == OK


func close() -> void:
	if _ws:
		_ws.close()
		_ws.poll()
	_ws = null
	ready = false
	_wait = INF


func _open() -> void:
	_ws = WebSocketPeer.new()
	_ws.supported_protocols = ["mqtt"]
	_ws.inbound_buffer_size = 1 << 18
	_ws.outbound_buffer_size = 1 << 18
	_greeted = false
	_age = 0.0
	_in.clear()
	if _ws.connect_to_url(url) != OK:
		_drop()


func _drop() -> void:
	if _ws:
		_ws.close()
	_ws = null
	ready = false
	_wait = 3.0


func _text(s: String) -> PackedByteArray:
	var b: PackedByteArray = s.to_utf8_buffer()
	return PackedByteArray([b.size() >> 8, b.size() & 255]) + b


func _write(kind: int, body: PackedByteArray) -> int:
	var head: PackedByteArray = [kind]
	var n: int = body.size()
	while true:
		head.append(n & 127 | (128 if n > 127 else 0))
		n >>= 7
		if n == 0:
			break
	return _ws.send(head + body)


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
			_drop()
			return false
	if size > 1 << 17:
		_drop()
		return false
	if _in.size() < at + size:
		return false
	var kind: int = _in[0] >> 4
	var body: PackedByteArray = _in.slice(at, at + size)
	_in = _in.slice(at + size)
	if kind == 2 and size == 2:
		if body[1] != 0:
			_drop()
			return false
		_write(0x82, PackedByteArray([0, 1]) + _text(topic) + PackedByteArray([0]))
	elif kind == 9:
		ready = true
		_ping = 15.0
	elif kind == 3 and size > 2:
		var skip: int = 2 + (body[0] << 8 | body[1])
		if size > skip:
			messages.append(body.slice(skip))
	return true
