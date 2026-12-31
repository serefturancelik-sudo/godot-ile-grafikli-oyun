extends Node
## Ses yöneticisi. Oynatıcıları havuzda tutar, her atışta yeni düğüm yaratmaz (Object Pool).

const NAMES: Array[String] = ["shot", "rocket", "boom_small", "boom_medium", "boom_big", "siren", "click", "buy", "deny",
	"hit", "hurt", "geiger", "jet", "launch", "door", "slide", "achieve", "music_menu", "music_battle", "music_victory"]
const LOOPED: Array[String] = ["siren", "geiger", "music_menu", "music_battle", "music_victory"]

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _loops: Dictionary = {}
var _music: AudioStreamPlayer
var _track: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus: String in ["Music", "SFX"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	for n: String in NAMES:
		var s: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % n)
		s.loop = n in LOOPED
		_streams[n] = s
	for i: int in 10:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	for i: int in 14:
		var p3: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.unit_size = 9.0
		p3.max_distance = 140.0
		add_child(p3)
		_pool_3d.append(p3)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	apply_volume()


func apply_volume() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, float(GameData.settings["music"]) * 0.7)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(0.0001, float(GameData.settings["sfx"]))))


func play(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	for p: AudioStreamPlayer in _pool:
		if not p.playing:
			p.stream = _streams[sound]
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			return


func play_at(sound: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	for p: AudioStreamPlayer3D in _pool_3d:
		if not p.playing:
			p.stream = _streams[sound]
			p.global_position = pos
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			return


## Siren, Geiger gibi sürekli sesleri açar veya kapatır.
func set_loop(sound: String, on: bool, volume_db: float = 0.0) -> void:
	if on and not _loops.has(sound):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.stream = _streams[sound]
		p.bus = "SFX"
		p.volume_db = volume_db
		add_child(p)
		p.play()
		_loops[sound] = p
	elif not on and _loops.has(sound):
		_loops[sound].queue_free()
		_loops.erase(sound)


func music(track: String) -> void:
	if track == _track:
		return
	_track = track
	_music.stream = _streams[track]
	_music.play()


func stop_loops() -> void:
	for s: String in _loops.keys():
		set_loop(s, false)
