extends Node
## Dokunmatik kamera: iki parmak birlikte kullanılınca kamera sıçramamalı. Tarayıcıda Godot event.relative'i
## yanlış hesaplar (parmağın sırasına göre saklar); burada o hata taklit edilir.

var _bad: int = 0


func check(ok: bool, text: String) -> void:
	print("GECTI " if ok else "KALDI ", text)
	_bad += int(not ok)


func touch(i: int, at: Vector2, down: bool) -> InputEventScreenTouch:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.index = i
	e.position = at
	e.pressed = down
	return e


func drag(i: int, at: Vector2, wrong: Vector2) -> InputEventScreenDrag:
	var e: InputEventScreenDrag = InputEventScreenDrag.new()
	e.index = i
	e.position = at
	e.relative = wrong
	return e


func _ready() -> void:
	GameData.persist = false
	var g: BoxMatch = (load("res://scenes/box.tscn") as PackedScene).instantiate()
	add_child(g)
	await get_tree().process_frame
	g.state = BoxMatch.PLAY
	var hud: BoxHud
	for c: Node in g.find_children("*", "", true, false):
		if c is BoxHud:
			hud = c
	var u: BoxMatch.Unit = g.units[g.me]
	var s: Vector2 = hud.size
	u.angle = 0.0
	hud._input(touch(0, Vector2(150, s.y - 160), true))
	hud._input(touch(1, Vector2(s.x * 0.6, 300), true))
	var most: float = 0.0
	for k: int in 20:
		var before: float = u.angle
		hud._input(drag(0, Vector2(150 + k, s.y - 200), Vector2(-500, 200)))
		hud._input(drag(1, Vector2(s.x * 0.6 + 4 * (k + 1), 300), Vector2(500, -200)))
		most = maxf(most, absf(u.angle - before))
	check(u.angle > 0.05 and most < 0.1, "kutu: iki parmakta kamera sicramiyor (en buyuk adim %.3f, toplam %.2f)" % [most, u.angle])
	check(g.move.length() > 0.3, "kutu: yuruyen parmak kamerayi cevirmiyor, yurutuyor")
	hud._input(touch(1, Vector2.ZERO, false))
	var f: Vector3 = hud._spot(5)
	hud._input(touch(1, Vector2(f.x, f.y), true))
	check((g.make_input()[2] & 4) != 0, "kutu: ATES gidiyor")
	var a: float = u.angle
	hud._input(drag(1, Vector2(f.x + 20, f.y), Vector2(900, 0)))
	check(u.angle > a and u.angle - a < 0.4, "kutu: ATES basiliyken donuyor")
	hud._input(touch(1, Vector2(f.x + 20, f.y), false))
	g.make_input()
	check((g.make_input()[2] & 4) == 0, "kutu: birakinca duruyor")
	g.queue_free()
	print("SONUC ", "HEPSI GECTI" if _bad == 0 else "KALDI")
	get_tree().quit(_bad)
