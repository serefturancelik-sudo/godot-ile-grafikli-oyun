class_name RoomPeer
extends MultiplayerPeerExtension
## İki yolu tek bağlantı gibi gösterir: WebRTC (doğrudan, hızlı) ve aracı sunucu (modemler doğrudan yolu engelleyince).
## Kurucuda ikisi birden açıktır, her arkadaş kendi yolundan gelir. Katılan bunu yalnızca aracı yolda kullanır.
##
## Konular:  nuksav/2/<kod>/h          katılandan kurucuya: 4 bayt kimlik + tür + veri
##           nuksav/2/<kod>/<kimlik>   kurucudan katılana: tür + veri

enum { HELLO = 1, DATA = 2, BYE = 3, ALIVE = 4, FAST = 5 }  # FAST: kaybolabilen paket (konumlar)

const DEFAULT_SERVERS: PackedStringArray = ["wss://broker.hivemq.com:8884/mqtt", "wss://broker.emqx.io:8084/mqtt", "wss://mqtt.eclipseprojects.io:443/mqtt"]
const SILENCE: float = 30.0  ## bu kadar sn ses gelmezse karşı taraf gitmiş sayılır

## Aracı yoldaki bir arkadaş
class Far:
	var link: RoomLink
	var quiet: float = 0.0
	var sent: float = 0.0
	var skip: bool = false

var rtc: WebRTCMultiplayerPeer  ## yalnız kurucuda
var patience: float = SILENCE
var _id: int
var _base: String
var _links: Array[RoomLink] = []
var _far: Dictionary = {}  # kimlik -> Far
var _queue: Array = []  # [gönderen, veri, tür]
var _status: ConnectionStatus = CONNECTION_CONNECTING
var _target: int = 0
var _mode: TransferMode = TRANSFER_MODE_RELIABLE
var _refuse: bool = false
var _knock: float = 0.0


static func servers() -> PackedStringArray:
	var test: String = OS.get_environment("NUKE_RELAY")  # testler yerel sunucu kullanır
	return PackedStringArray([test]) if test != "" else DEFAULT_SERVERS


static func make_host(room: String, p_rtc: WebRTCMultiplayerPeer) -> RoomPeer:
	var p: RoomPeer = RoomPeer.new()
	p._id = 1
	p._status = CONNECTION_CONNECTED
	p.rtc = p_rtc
	p_rtc.peer_connected.connect(func(peer: int) -> void: p.peer_connected.emit(peer))
	p_rtc.peer_disconnected.connect(func(peer: int) -> void: p.peer_disconnected.emit(peer))
	p._listen(room, "h")
	return p


static func make_client(room: String) -> RoomPeer:
	var p: RoomPeer = RoomPeer.new()
	p._id = randi_range(2, 2147483646)
	p._listen(room, str(p._id))
	return p


func _listen(room: String, name: String) -> void:
	_base = "nuksav/2/%s/" % room
	for s: String in servers():
		_links.append(RoomLink.new(s, _base + name))


## Kurucu hangi sunucuya ulaşabildi? Hiçbiri yoksa false.
func relay_ready() -> bool:
	return _links.any(func(l: RoomLink) -> bool: return l.ready)


## Net her karede çağırır; süreler gerçek saatle değil burada sayılır: oyun arka planda donunca kimse atılmaz.
func tick(delta: float) -> void:
	delta = minf(delta, 0.25)
	for l: RoomLink in _links:
		l.poll(delta)
		while not l.messages.is_empty():
			_receive(l, l.messages.pop_front())
	if _id != 1 and _status == CONNECTION_CONNECTING:
		_knock -= delta
		if _knock <= 0.0:
			_knock = 1.5
			for l: RoomLink in _links:
				l.publish(_base + "h", _stamp(HELLO))
	for peer: int in _far.keys():
		var f: Far = _far[peer]
		f.quiet += delta
		f.sent += delta
		if f.sent > 2.0:
			_send(peer, ALIVE, PackedByteArray())
		if f.quiet > patience:
			_lose(peer)


func _stamp(kind: int) -> PackedByteArray:
	return PackedByteArray([_id >> 24 & 255, _id >> 16 & 255, _id >> 8 & 255, _id & 255, kind])


func _send(peer: int, kind: int, data: PackedByteArray) -> bool:
	var f: Far = _far[peer]
	f.sent = 0.0
	if _id == 1:
		return f.link.publish(_base + str(peer), PackedByteArray([kind]) + data)
	return f.link.publish(_base + "h", _stamp(kind) + data)


func _receive(l: RoomLink, m: PackedByteArray) -> void:
	var from: int = 1
	var at: int = 0
	if _id == 1:
		if m.size() < 5:
			return
		from = m[0] << 24 | m[1] << 16 | m[2] << 8 | m[3]
		at = 4
		if from < 2 or from > 2147483646:
			return
	elif m.is_empty():
		return
	var kind: int = m[at]
	if kind == HELLO:
		if not _far.has(from):
			if _id == 1 and (_refuse or _far.size() >= 16):
				return
			var f: Far = Far.new()
			f.link = l
			_far[from] = f
			if _id == 1:
				_send(from, HELLO, PackedByteArray())
			_status = CONNECTION_CONNECTED
			peer_connected.emit(from)
		elif _id == 1:  # cevabımız kaybolmuş
			_send(from, HELLO, PackedByteArray())
		return
	if not _far.has(from) or (_far[from] as Far).link != l:
		return
	(_far[from] as Far).quiet = 0.0
	if kind == BYE:
		_lose(from)
	elif kind == DATA or kind == FAST:
		_queue.append([from, m.slice(at + 1), TRANSFER_MODE_RELIABLE if kind == DATA else TRANSFER_MODE_UNRELIABLE_ORDERED])


func _lose(peer: int) -> void:
	_far.erase(peer)
	if _id != 1:
		_status = CONNECTION_DISCONNECTED
	peer_disconnected.emit(peer)


func _poll() -> void:
	if rtc:
		rtc.poll()
		while rtc.get_available_packet_count() > 0:
			var from: int = rtc.get_packet_peer()
			var how: TransferMode = rtc.get_packet_mode()
			_queue.append([from, rtc.get_packet(), how])


func _put_packet_script(data: PackedByteArray) -> Error:
	if rtc and (_target <= 0 or not _far.has(_target)) and not rtc.get_peers().is_empty():
		rtc.set_target_peer(_target)
		rtc.transfer_mode = _mode
		rtc.put_packet(data)
	for peer: int in _far.keys():
		if _target == 0 or _target == peer or (_target < 0 and _target != -peer):
			if _mode == TRANSFER_MODE_RELIABLE:
				_send(peer, DATA, data)
			else:
				var f: Far = _far[peer]
				if data.size() > 300:  # anlık görüntünün yarısı yeter, herkese açık sunucuyu yormayalım
					f.skip = not f.skip
					if f.skip:
						continue
				_send(peer, FAST, data)
	return OK


func _get_packet_script() -> PackedByteArray:
	return _queue.pop_front()[1] if not _queue.is_empty() else PackedByteArray()


func _get_available_packet_count() -> int:
	return _queue.size()


func _get_packet_peer() -> int:
	return _queue[0][0] if not _queue.is_empty() else 0


func _get_packet_mode() -> TransferMode:
	return _queue[0][2] if not _queue.is_empty() else TRANSFER_MODE_RELIABLE


func _get_packet_channel() -> int:
	return 0


func _get_max_packet_size() -> int:
	return 1 << 16


func _get_connection_status() -> ConnectionStatus:
	return _status


func _get_unique_id() -> int:
	return _id


func _is_server() -> bool:
	return _id == 1


func _is_server_relay_supported() -> bool:
	return false


func _set_target_peer(peer: int) -> void:
	_target = peer


func _set_transfer_mode(p_mode: TransferMode) -> void:
	_mode = p_mode


func _get_transfer_mode() -> TransferMode:
	return _mode


func _set_transfer_channel(_channel: int) -> void:
	pass


func _get_transfer_channel() -> int:
	return 0


func _set_refuse_new_connections(on: bool) -> void:
	_refuse = on


func _is_refusing_new_connections() -> bool:
	return _refuse


func _disconnect_peer(peer: int, force: bool) -> void:
	if _far.has(peer):
		_send(peer, BYE, PackedByteArray())
		_far.erase(peer)
		if not force:
			peer_disconnected.emit(peer)
	elif rtc and rtc.has_peer(peer):
		rtc.disconnect_peer(peer, force)


func _close() -> void:
	for peer: int in _far.keys():
		_send(peer, BYE, PackedByteArray())
	_far.clear()
	_queue.clear()
	for l: RoomLink in _links:
		l.close()
	_links.clear()
	if rtc:
		rtc.close()
	_status = CONNECTION_DISCONNECTED
