extends Node
## Çok oyunculu bağlantı. Oyuncular WebRTC ile doğrudan birbirine bağlanır; oda kuran cihaz hakemdir.
##
##   1) Kurucu, eşleştirme sunucusuna "oda-123456" adıyla kaydolur.
##   2) Katılan, aynı adrese bağlantı teklifi (OFFER) yollar, kurucu ANSWER ile cevaplar.
##   3) Bağlantı kurulunca eşleştirme sunucusu aradan çıkar; oyun verisi oradan geçmez.
##   4) Modemler doğrudan bağlantıya izin vermezse (farklı evler, mobil internet) katılan aracı sunucuya
##      geçer: RoomPeer. Kurucu iki yolu da aynı anda dinler.
##
## Can, skor, botlar ve patlamalar yalnızca kurucuda hesaplanır. Katılanlar kendi hareketini ve
## atışını yollar, saniyede 20 kez gelen anlık görüntüyle (snapshot) dünyayı günceller.

signal lobby_changed
signal closed(reason: String)

enum Mode { SOLO, HOST, CLIENT }

const VERSION: int = 4
const MAX_PLAYERS: int = 8
const TEAM_SIZE: int = 6
const SITE: String = "https://serefturancelik-sudo.github.io/godot-ile-grafikli-oyun/oyna/?oda="
const SIGNAL_URL: String = "wss://0.peerjs.com/peerjs"
const ROOM_PREFIX: String = "nukleer-savasi-oda-"
## Son satır PeerJS'in herkese açık aktarıcısı (TURN)
const ICE: Dictionary = {"iceServers": [{"urls": ["stun:stun.l.google.com:19302"]}, {"urls": ["stun:stun.cloudflare.com:3478"]},
	{"urls": ["turn:eu-0.turn.peerjs.com:3478", "turn:us-0.turn.peerjs.com:3478"], "username": "peerjs", "credential": "peerjsp"}]}
const SEND_EVERY: int = 3  # fizik adımı: 60 / 3 = saniyede 20 paket
const HEAD: int = 5
const STRIDE: int = 9
const LOAD_TIMEOUT: float = 25.0
const DIRECT_TIME: float = 8.0  ## doğrudan yol bu kadar sn denenir, sonra aracıya geçilir
const JOIN_TIME: float = 60.0  ## kurucu kodu yollamak için oyundan çıkmış olabilir, dönmesi beklenir

var mode: Mode = Mode.SOLO
var code: String = ""
## Odadaki oyuncular: peer kimliği -> {"name", "team"}
var players: Dictionary = {}
## Maç dizilişi: 12 yer, her biri {"team", "index", "name", "peer"} (peer 0 = bot)
var roster: Array = []
var map: int = 0
var level: int = 1
var game: MatchManager
var playing: bool = false
var _rtc: WebRTCMultiplayerPeer
var _room: RoomPeer  # kurucuda hep, katılanda yalnız aracı yoldayken
var _token: int = 0  # kopunca aynı belirteçle dönülür, yoksa sunucu kodu dolu sanır
var _conns: Dictionary = {}  # karşı tarafın eşleştirme adı -> WebRTCPeerConnection
var _ws: WebSocketPeer
var _ws_id: String = ""
var _host_wait: float = 0.0
var _known: bool = false  # oda kodu bir kez ekrana çıktı, artık değişmez
var _beat: float = 0.0
var _retry: float = 0.0
var _join_left: float = 0.0
var _loaded: Dictionary = {}
var _load_left: float = 0.0
var _begun: bool = false
var _tick: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connection_failed.connect(func() -> void: _go_relay.call_deferred())
	multiplayer.server_disconnected.connect(func() -> void: _fail("Oda kapandı: kurucu ayrıldı."))


func active() -> bool:
	return mode != Mode.SOLO


func is_client() -> bool:
	return mode == Mode.CLIENT


func my_id() -> int:
	return multiplayer.get_unique_id() if active() else 1


# ---------------------------------------------------------------- Oda kurma ve katılma

func host_room() -> void:
	leave()
	mode = Mode.HOST
	map = int(GameData.settings["map"])
	level = int(GameData.settings["difficulty"])
	_rtc = WebRTCMultiplayerPeer.new()
	if _rtc.create_server() != OK:
		_fail("Çok oyunculu mod bu cihazda çalışmıyor.")
		return
	players = {1: {"name": GameData.player_name, "team": 0}}
	_new_code()


func _new_code(room: String = "%06d" % randi_range(100000, 999999)) -> void:
	code = room
	if _room:  # kod doluymuş, yenisiyle baştan
		_room.rtc = null
		_room.close()
		_rtc = WebRTCMultiplayerPeer.new()
		_rtc.create_server()
	_room = RoomPeer.make_host(code, _rtc)
	_room.patience = 90.0
	multiplayer.multiplayer_peer = _room
	_token = randi()
	_connect_signal(ROOM_PREFIX + code)


func join_room(room: String) -> void:
	leave()
	mode = Mode.CLIENT
	code = room
	_join_left = JOIN_TIME
	_token = randi()
	if OS.get_environment("NUKE_ONLY_RELAY") != "":  # testler
		_go_relay()
	else:
		_connect_signal(ROOM_PREFIX + "o-%d%d" % [randi(), randi()])


func leave() -> void:
	if _ws:
		_ws.close()
	_ws = null
	_ws_id = ""
	_host_wait = 0.0
	_known = false
	for c: WebRTCPeerConnection in _conns.values():
		c.close()
	_conns.clear()
	if _room:
		_room.close()
	_room = null
	if _rtc:
		_rtc.close()
	_rtc = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = Mode.SOLO
	code = ""
	players.clear()
	roster.clear()
	_loaded.clear()
	playing = false
	_begun = false


func _fail(reason: String) -> void:
	if not active():
		return
	leave()
	closed.emit(reason)


# ---------------------------------------------------------------- Eşleştirme (PeerJS sunucusu)

func _connect_signal(id: String) -> void:
	_ws_id = id
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 18
	var base: String = OS.get_environment("NUKE_SIGNAL")  # testler yerel sunucu kullanır
	if _ws.connect_to_url("%s?key=peerjs&id=%s&token=%d&version=1.5.4" % [base if base != "" else SIGNAL_URL, id, _token]) != OK:
		_ws = null


## Doğrudan yol olmadı: aynı kodla aracı sunucudan dene.
func _go_relay() -> void:
	if mode != Mode.CLIENT or _room or not players.is_empty():
		return
	if _ws:
		_ws.close()
	_ws = null
	for c: WebRTCPeerConnection in _conns.values():
		c.close()
	_conns.clear()
	_room = RoomPeer.make_client(code)
	multiplayer.multiplayer_peer = _room
	if _rtc:
		_rtc.close()
	_rtc = null


## Mesajlar PeerJS biçimindedir; sunucu başka biçimi kabul etmez.
func _signal(type: String, dst: String, payload: Dictionary = {}) -> void:
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		var m: Dictionary = {"type": type, "dst": dst}
		if not payload.is_empty():
			m["payload"] = payload
		_ws.send_text(JSON.stringify(m))


func _process(delta: float) -> void:
	if _room:
		_room.tick(delta)
		if _room == null:
			return
		if mode == Mode.HOST and not _known:  # eşleştirme sunucusu cevap vermiyorsa aracı sunucu da yeter
			_host_wait += minf(delta, 0.25)
			if _host_wait > 5.0 and _room.relay_ready():
				_known = true
				lobby_changed.emit()
			elif _host_wait > 20.0:
				_fail("İnternete ulaşılamadı. Bağlantını kontrol et.")
				return
	if mode == Mode.CLIENT and _join_left > 0.0:
		_join_left -= minf(delta, 0.25)
		if _join_left < JOIN_TIME - DIRECT_TIME:
			_go_relay()
		if _join_left <= 0.0:
			_fail("Odaya bağlanılamadı. Kodu kontrol et; odayı kuran arkadaşın oyunu ekranda açık tutmalı.")
			return
	if _load_left > 0.0:
		_load_left -= delta
		if _load_left <= 0.0:
			_begin.rpc()
	if _ws == null:
		if mode == Mode.HOST and not playing and _ws_id != "":  # kayıt koptuysa aynı kodla yeniden aç
			_retry -= delta
			if _retry <= 0.0:
				_retry = 5.0
				_connect_signal(_ws_id)
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			_beat -= delta
			if _beat <= 0.0:
				_beat = 10.0
				_ws.send_text('{"type":"HEARTBEAT"}')
			while _ws and _ws.get_available_packet_count() > 0:
				var m: Variant = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
				if m is Dictionary:
					_on_signal(m)
		WebSocketPeer.STATE_CLOSED:
			_ws = null
			_go_relay()  # katılan: aracıdan dene. Kurucu: 5 sn sonra aynı kodla yeniden kaydolur
			if mode == Mode.HOST and _retry <= 0.0:
				_retry = 1.0


func _on_signal(m: Dictionary) -> void:
	var src: String = str(m.get("src", ""))
	var p: Dictionary = m["payload"] if m.get("payload") is Dictionary else {}
	match str(m.get("type", "")):
		"OPEN":
			_known = true
			if mode == Mode.CLIENT:
				_offer()
			lobby_changed.emit()
		"ID-TAKEN":
			if mode == Mode.HOST and players.size() == 1 and not _known:
				_new_code()
		"OFFER":
			if mode == Mode.HOST:
				_answer(src, p)
		"ANSWER":
			if mode == Mode.CLIENT and _conns.has(src):
				(_conns[src] as WebRTCPeerConnection).set_remote_description("answer", _sdp(p))
		"CANDIDATE":
			if _conns.has(src):
				var c: Dictionary = p["candidate"] if p.get("candidate") is Dictionary else {}
				(_conns[src] as WebRTCPeerConnection).add_ice_candidate(str(c.get("sdpMid", "")), int(c.get("sdpMLineIndex", 0)), str(c.get("candidate", "")))
		"EXPIRE":
			if mode == Mode.CLIENT and players.is_empty():
				_go_relay()  # kurucunun kaydı düşmüş olabilir, aracıda bekliyor olabilir


func _sdp(p: Dictionary) -> String:
	return str(p["sdp"].get("sdp", "")) if p.get("sdp") is Dictionary else ""


func _connection(other: String, peer: int) -> WebRTCPeerConnection:
	# Katılanın kimliği bağlantı adında taşınır: "dc_<kimlik>"
	var link: String = "dc_%d" % (_rtc.get_unique_id() if mode == Mode.CLIENT else peer)
	var c: WebRTCPeerConnection = WebRTCPeerConnection.new()
	c.initialize(ICE)
	c.session_description_created.connect(func(type: String, sdp: String) -> void:
		c.set_local_description(type, sdp)
		var m: Dictionary = {"sdp": {"type": type, "sdp": sdp}, "type": "data", "connectionId": link}
		if type == "offer":
			m.merge({"label": link, "reliable": true, "serialization": "none"})
		_signal(type.to_upper(), other, m))
	c.ice_candidate_created.connect(func(media: String, index: int, cand: String) -> void:
		_signal("CANDIDATE", other, {"candidate": {"candidate": cand, "sdpMid": media, "sdpMLineIndex": index}, "type": "data", "connectionId": link}))
	_conns[other] = c
	if _rtc.add_peer(c, peer) != OK:
		return null
	return c


func _offer() -> void:
	_rtc = WebRTCMultiplayerPeer.new()
	if _rtc.create_client(randi_range(2, 2147483646)) != OK:
		_fail("Çok oyunculu mod bu cihazda çalışmıyor.")
		return
	multiplayer.multiplayer_peer = _rtc
	var c: WebRTCPeerConnection = _connection(ROOM_PREFIX + code, 1)
	if c == null or c.create_offer() != OK:
		_fail("Bağlantı başlatılamadı.")


func _answer(src: String, p: Dictionary) -> void:
	var peer: int = int(str(p.get("connectionId", "")).trim_prefix("dc_"))
	if _rtc == null or playing or players.size() >= MAX_PLAYERS or peer < 2 or _conns.has(src) or _rtc.has_peer(peer):
		return
	var c: WebRTCPeerConnection = _connection(src, peer)
	if c:
		c.set_remote_description("offer", _sdp(p))


# ---------------------------------------------------------------- Lobi

func _on_peer_connected(peer: int) -> void:
	if mode == Mode.CLIENT and peer == 1:
		_hello.rpc_id(1, GameData.player_name, VERSION)


func _on_peer_disconnected(peer: int) -> void:
	if mode != Mode.HOST or not players.has(peer):
		return
	var who: String = players[peer]["name"]
	players.erase(peer)
	if playing and is_instance_valid(game):
		for s: Soldier in game.soldiers:
			if s.peer == peer:
				s.peer = 0
				(s as NetSoldier).remote = false  # yerini yapay zekâ alır
	_say.rpc("%s ayrıldı, yerine bot geçti." % who if playing else "%s ayrıldı." % who)
	_check_loaded()
	_send_lobby()


@rpc("any_peer", "reliable")
func _hello(who: String, version: int) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if mode != Mode.HOST or players.has(peer):
		return
	if version != VERSION or playing or players.size() >= MAX_PLAYERS:
		_kick.rpc_id(peer, "Oyun sürümlerin farklı. İkiniz de en son sürümü açın." if version != VERSION else "Odaya şu an girilemiyor.")
		return
	who = who.strip_edges().left(16)
	players[peer] = {"name": who if who != "" else "Oyuncu", "team": _team_for_friend()}
	_send_lobby()


@rpc("authority", "reliable")
func _kick(reason: String) -> void:
	_fail(reason)


## Arkadaşlar kurucunun takımında başlar; takım dolarsa öbürüne geçer. Lobide değiştirilebilir.
func _team_for_friend() -> int:
	var mine: int = players[1]["team"]
	return mine if _team_count(mine) < TEAM_SIZE else 1 - mine


func _team_count(team: int) -> int:
	var n: int = 0
	for p: Dictionary in players.values():
		n += int(p["team"] == team)
	return n


func _send_lobby() -> void:
	_lobby.rpc(players, map, level)
	lobby_changed.emit()


@rpc("authority", "reliable")
func _lobby(p: Dictionary, p_map: int, p_level: int) -> void:
	players = p
	map = p_map
	level = p_level
	_join_left = 0.0
	if _ws:  # bağlandık, eşleştirme sunucusuna artık gerek yok
		_ws.close()
		_ws = null
	lobby_changed.emit()


## Kurucu harita veya zorluğu değiştirir.
func set_match(p_map: int, p_level: int) -> void:
	map = p_map
	level = p_level
	_send_lobby()


func switch_team() -> void:
	if mode == Mode.HOST:
		_switch(1)
	else:
		_ask_switch.rpc_id(1)


@rpc("any_peer", "reliable")
func _ask_switch() -> void:
	_switch(multiplayer.get_remote_sender_id())


func _switch(peer: int) -> void:
	if mode != Mode.HOST or playing or not players.has(peer):
		return
	var to: int = 1 - int(players[peer]["team"])
	if _team_count(to) < TEAM_SIZE:
		players[peer]["team"] = to
		_send_lobby()


# ---------------------------------------------------------------- Maçın başlaması

## 12 kişilik dizilişi kurar: önce insanlar, boş kalan yerlere botlar.
static func make_roster(people: Dictionary) -> Array:
	var out: Array = []
	for team: int in 2:
		var ids: Array = people.keys().filter(func(id: int) -> bool: return people[id]["team"] == team)
		ids.sort()
		var names: Array[String] = Bot.NAMES_BLUE if team == 0 else Bot.NAMES_RED
		for i: int in TEAM_SIZE:
			if i < ids.size():
				out.append({"team": team, "index": i, "name": people[ids[i]]["name"], "peer": ids[i]})
			else:
				out.append({"team": team, "index": i, "name": names[i % names.size()], "peer": 0})
	return out


func start_solo() -> void:
	leave()
	map = int(GameData.settings["map"])
	level = int(GameData.settings["difficulty"])
	roster = make_roster({1: {"name": GameData.player_name, "team": 0}})


func start_match() -> void:
	_start.rpc(make_roster(players), map, level)


@rpc("authority", "call_local", "reliable")
func _start(p_roster: Array, p_map: int, p_level: int) -> void:
	roster = p_roster
	map = p_map
	level = p_level
	playing = true
	if _room:
		_room.patience = RoomPeer.SILENCE
	_begun = false
	_loaded.clear()
	if _ws:  # maç sürerken odaya girilemez
		_ws.close()
		_ws = null
	_retry = 0.0
	_load_left = LOAD_TIMEOUT if mode == Mode.HOST else 0.0
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/match.tscn")


## Her cihaz haritayı kurunca haber verir; hepsi hazır olunca maç aynı anda başlar.
func match_ready(m: MatchManager) -> void:
	game = m
	if mode == Mode.CLIENT:
		_im_loaded.rpc_id(1)
		if _begun:
			game.begin()
	else:
		_loaded[1] = true
		_check_loaded()


@rpc("any_peer", "reliable")
func _im_loaded() -> void:
	_loaded[multiplayer.get_remote_sender_id()] = true
	_check_loaded()


func _check_loaded() -> void:
	if mode != Mode.HOST or not playing or _begun or not is_instance_valid(game):
		return
	for id: int in players:
		if not _loaded.has(id):
			return
	_begin.rpc()


@rpc("authority", "call_local", "reliable")
func _begin() -> void:
	_load_left = 0.0
	if _begun:
		return
	_begun = true
	if _in_game():
		game.begin()


func match_over() -> void:
	playing = false
	if _room:
		_room.patience = 90.0


func _in_game() -> bool:
	return playing and is_instance_valid(game) and game.is_inside_tree()


@rpc("authority", "call_local", "reliable")
func _say(text: String) -> void:
	Events.chat.emit("Sistem", text, Color(1, 0.9, 0.5))


# ---------------------------------------------------------------- Oyun verisi: saniyede 20 paket

func _physics_process(_delta: float) -> void:
	if not active() or not _in_game() or not game.running:
		return
	_tick += 1
	if _tick % SEND_EVERY:
		return
	if mode == Mode.HOST:
		_snapshot.rpc(pack())
	else:
		var p: Player = game.player
		_move.rpc_id(1, p.lives, p.global_position, p.yaw, p.pitch, p.slot + int(p.sliding > 0.0) * 4)


func pack() -> PackedFloat32Array:
	var d: PackedFloat32Array = PackedFloat32Array([game.time_left, game.score[0], game.score[1], game.big_timer, float(game.danger)])
	for s: Soldier in game.soldiers:
		var p: Vector3 = s.global_position
		d.append_array([p.x, p.y, p.z, s.yaw if s is Player else s.rotation.y, s.pitch, s.hp, float(int(s.alive) + s.slot * 2 + int(s.sliding > 0.0) * 8), s.lives, s.kills])
	return d


@rpc("authority", "unreliable_ordered")
func _snapshot(d: PackedFloat32Array) -> void:
	if not _in_game() or d.size() != HEAD + STRIDE * game.soldiers.size():
		return
	game.time_left = d[0]
	game.score = [int(d[1]), int(d[2])]
	if game.danger:
		game.big_timer = d[3]
	for i: int in game.soldiers.size():
		var o: int = HEAD + i * STRIDE
		game.soldiers[i].sync(Vector3(d[o], d[o + 1], d[o + 2]), d[o + 3], d[o + 4], d[o + 5], int(d[o + 6]), int(d[o + 7]), int(d[o + 8]))


@rpc("any_peer", "unreliable_ordered")
func _move(lives: int, pos: Vector3, yaw: float, pitch: float, slot: int) -> void:
	var s: NetSoldier = _sender()
	if s and s.alive and s.lives == lives and pos.is_finite() and is_finite(yaw) and is_finite(pitch):
		pos = pos.clamp(Vector3(-Arena.HALF_X, 0, -Arena.HALF_Z), Vector3(Arena.HALF_X, 20, Arena.HALF_Z))
		s.receive(pos, yaw, clampf(pitch, -1.2, 1.2), slot & 3, slot & 4)


## İsteği yollayan oyuncunun askeri.
func _sender() -> NetSoldier:
	if mode == Mode.HOST and _in_game() and game.running:
		var peer: int = multiplayer.get_remote_sender_id()
		for s: Soldier in game.soldiers:
			if s.peer == peer:
				return s as NetSoldier
	return null


# ---------------------------------------------------------------- Oyun olayları

## Yerel atışı diğerlerine bildirir. victim: vurulan askerin numarası (-1 yok).
func shot(s: Soldier, end: Vector3, normal: Vector3, kind: int, victim: int, head: bool) -> void:
	if mode == Mode.HOST:
		_show_shot.rpc(s.id, end, normal, kind)
	elif mode == Mode.CLIENT:
		_shoot.rpc_id(1, end, normal, kind, victim, head)


@rpc("authority", "unreliable")
func _show_shot(id: int, end: Vector3, normal: Vector3, kind: int) -> void:
	if _in_game() and id != game.player.id:
		game.soldiers[id].show_shot(end, normal, kind)


@rpc("any_peer", "reliable")
func _shoot(end: Vector3, normal: Vector3, kind: int, victim: int, head: bool) -> void:
	var s: NetSoldier = _sender()
	if s == null or not s.alive or game.frozen or not s.may_shoot() or not end.is_finite() or not normal.is_finite():
		return
	s.show_shot(end, normal, kind)
	_show_shot.rpc(s.id, end, normal, kind)
	if victim < 0 or victim >= game.soldiers.size():
		return
	var v: Soldier = game.soldiers[victim]
	# Hakem denetimi: düşman mı, mermi gerçekten yakınına mı gitti?
	if v.team != s.team and v.global_position.distance_to(end) < 5.0:
		v.take_damage(Soldier.HUMAN_DAMAGE * (2.0 if head else 1.0), s, "TÜFEK")


func ask_bomb(bomb: BombType, from: Vector3, target: Vector3) -> void:
	_ask_bomb.rpc_id(1, String(bomb.id), from, target)


@rpc("any_peer", "reliable")
func _ask_bomb(id: String, from: Vector3, target: Vector3) -> void:
	var s: NetSoldier = _sender()
	var b: BombType = GameData.bomb(id)
	if s == null or b == null or not from.is_finite() or not target.is_finite():
		return
	if not s.alive or game.frozen or game.refusal(b) != "":
		_refund.rpc_id(multiplayer.get_remote_sender_id(), id, game.refusal(b))
		return
	if from.distance_to(s.global_position) > 6.0:
		from = s.eye()
	game.use_bomb(s, from, target, b)


@rpc("authority", "reliable")
func _refund(id: String, reason: String) -> void:
	GameData.inventory[id] = GameData.count(id) + 1
	GameData.save_game()
	Events.chat.emit("Sistem", reason if reason != "" else "Atış iptal oldu, bomban geri verildi.", Color(1, 0.8, 0.3))


func bomb_used(s: Soldier, from: Vector3, target: Vector3, b: BombType) -> void:
	if mode == Mode.HOST:
		_bomb.rpc(s.id, String(b.id), from, target)


@rpc("authority", "reliable")
func _bomb(id: int, bomb: String, from: Vector3, target: Vector3) -> void:
	if _in_game():
		game.use_bomb(game.soldiers[id], from, target, GameData.bomb(bomb))


func exploded(pos: Vector3, b: BombType) -> void:
	if mode == Mode.HOST:
		_explode.rpc(pos, String(b.id))


@rpc("authority", "reliable")
func _explode(pos: Vector3, bomb: String) -> void:
	if _in_game():
		game.show_explosion(pos, GameData.bomb(bomb))


func detonated() -> void:
	if mode == Mode.HOST:
		_detonate.rpc()


@rpc("authority", "reliable")
func _detonate() -> void:
	if _in_game():
		game.detonate()


func died(victim: Soldier, killer: Soldier, weapon: String) -> void:
	if mode == Mode.HOST:
		_died.rpc(victim.id, killer.id if killer else -1, weapon)


@rpc("authority", "reliable")
func _died(victim: int, killer: int, weapon: String) -> void:
	if _in_game():
		var v: Soldier = game.soldiers[victim]
		v.hp = 0.0
		if v.alive:
			v.fall()
		game.on_death(v, game.soldiers[killer] if killer >= 0 else null, weapon)


func respawned(s: Soldier) -> void:
	if mode == Mode.HOST:
		_respawn.rpc(s.id)


@rpc("authority", "reliable")
func _respawn(id: int) -> void:
	if _in_game():
		game.respawn(game.soldiers[id])


func finished() -> void:
	if mode == Mode.HOST:
		_finish.rpc(game.score[0], game.score[1])


@rpc("authority", "reliable")
func _finish(blue: int, red: int) -> void:
	if _in_game():
		game.score = [blue, red]
		game.finish()
