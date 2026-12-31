class_name Player
extends Soldier
## İnsan oyuncu: klavye/fare veya dokunmatik girdi, omuz kamerası ve dört silah yuvası.

signal weapon_changed(slot: int)

enum Slot { RIFLE, ROCKET, AIR, SILO }

const SLOT_BOMB: Array[StringName] = [&"", &"small", &"medium", &"big"]

var camera: Camera3D
var bombs_used: int = 0
## Dokunmatik denetimlerin yazdığı değerler.
var touch_move: Vector2 = Vector2.ZERO
var touch_fire: bool = false
var touch_jump: bool = false
var touch_slide: bool = false
## Tarayıcı fare kilidi ve sıçrama süzgeci.
var mouse_look: MouseLook = MouseLook.new()
var _zoom: float = 0.0
var _cam_back: float = 3.6
var _cam_ball: SphereShape3D = SphereShape3D.new()
var _shake: float = 0.0
var _shake_time: float = 0.0
var _bomb_cooldown: float = 0.0
var _marker: Node3D
var _held_fire: bool = false
var _low_view: float = 0.0


func setup(p_game: MatchManager, p_team: int, p_index: int, p_name: String) -> void:
	camera = Camera3D.new()
	camera.fov = 68.0
	camera.far = 900.0
	camera.top_level = true
	_cam_ball.radius = 0.22
	add_child(camera)
	super.setup(p_game, p_team, p_index, p_name)
	Events.shake.connect(func(s: float, t: float) -> void:
		_shake = maxf(_shake, s)
		_shake_time = maxf(_shake_time, t))
	_make_marker()
	_place_camera(1.0)


func respawn() -> void:
	super.respawn()
	yaw = rotation.y
	pitch = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not alive or game.frozen or game.menu_open:
		return
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and not game.touch_mode:
		mouse_look.moved(self, event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			select((slot + 3) % 4)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			select((slot + 1) % 4)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_4:
			select(event.physical_keycode - KEY_1)
		elif event.physical_keycode == KEY_R:
			reload()
		elif event.physical_keycode == KEY_C or (event.physical_keycode == KEY_CTRL and not OS.has_feature("web")):  # tarayıcıda Ctrl+W sekmeyi kapatır
			touch_slide = true


func look(relative: Vector2) -> void:
	var s: float = 0.0026 * float(GameData.settings["sensitivity"]) * (1.0 - _zoom * 0.5)
	yaw = wrapf(yaw - relative.x * s, -PI, PI)
	pitch = clampf(pitch - relative.y * s, -1.1, 1.0)


func select(new_slot: int) -> void:
	if slot == new_slot:
		return
	slot = new_slot
	model.hold(SLOT_ITEM[slot])
	Sfx.play("click", -6.0)
	weapon_changed.emit(slot)


func current_bomb() -> BombType:
	return GameData.bomb(SLOT_BOMB[slot]) if slot > 0 else null


func think(delta: float) -> void:
	_bomb_cooldown -= delta
	var busy: bool = game.menu_open  # mağaza veya duraklatma açıkken asker durur
	var input: Vector2 = Vector2.ZERO if busy else touch_move
	if input == Vector2.ZERO and not busy:
		input.x = _axis(KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT)
		input.y = _axis(KEY_W, KEY_UP, KEY_S, KEY_DOWN)
		input = input.limit_length(1.0)
	var sprint: bool = Input.is_physical_key_pressed(KEY_SHIFT) or touch_move.length() > 0.95
	var speed: float = RUN_SPEED * (1.35 if sprint and input.y < -0.3 else 1.0) * (1.0 - _zoom * 0.4)
	rotation.y = yaw
	var dir: Vector3 = Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y)
	velocity.x = move_toward(velocity.x, dir.x * speed, delta * 45.0)
	velocity.z = move_toward(velocity.z, dir.z * speed, delta * 45.0)
	if is_on_floor() and not busy and (Input.is_physical_key_pressed(KEY_SPACE) or touch_jump):
		if sliding <= 0.0 or _can_stand():
			velocity.y = 7.6
			if sliding > 0.0:
				end_slide()
	touch_jump = false
	if touch_slide and not busy:
		# Duruyorken basılırsa baktığı yöne kayar
		if start_slide(dir if dir.length() > 0.1 else -global_basis.z):
			Events.player_slid.emit()
	touch_slide = false
	var pressed: bool = not busy and (touch_fire or not game.touch_mode and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	# Fareyi kilitlemek için yapılan tıklama silah ateşlemez
	var fire: bool = pressed and (game.touch_mode or not mouse_look.waiting())
	var aim: Vector3 = aim_point()
	if slot == Slot.RIFLE:
		if fire:
			if shoot_at(aim):
				pitch = minf(1.0, pitch + 0.0035)
	elif fire and not _held_fire and _bomb_cooldown <= 0.0:
		_use_bomb(aim)
	_held_fire = pressed
	_marker.visible = slot == Slot.AIR and game.strike_target == Vector3.INF
	if _marker.visible:
		_marker.global_position = ground_target(aim)


func _axis(neg: Key, neg2: Key, pos: Key, pos2: Key) -> float:
	return float(Input.is_physical_key_pressed(pos) or Input.is_physical_key_pressed(pos2)) - float(Input.is_physical_key_pressed(neg) or Input.is_physical_key_pressed(neg2))


## Ekran ortasındaki nişangâhın gösterdiği dünya noktası.
func aim_point() -> Vector3:
	var f: Vector3 = -camera.global_basis.z
	var start: Vector3 = camera.global_position + f * (camera.global_position.distance_to(eye()) + 0.4)
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start, start + f * 160.0, 3, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	return hit.get("position", start + f * 160.0)


func ground_target(aim: Vector3) -> Vector3:
	return Vector3(clampf(aim.x, -Arena.HALF_X + 6, Arena.HALF_X - 6), 0.15, clampf(aim.z, -Arena.HALF_Z + 6, Arena.HALF_Z - 6))


func _use_bomb(aim: Vector3) -> void:
	var bomb: BombType = current_bomb()
	if GameData.count(bomb.id) <= 0:
		Sfx.play("deny")
		_bomb_cooldown = 0.4
		Events.chat.emit("Sistem", "%s bomba kalmadı. Mağaza için B tuşuna bas." % bomb.title, Color(1, 0.8, 0.3))
		return
	var no: String = game.refusal(bomb)
	if no != "":
		Events.chat.emit("Sistem", no, Color(1, 0.7, 0.4))
		Sfx.play("deny")
		_bomb_cooldown = 0.4
		return
	GameData.use_bomb(bomb.id)
	bombs_used += 1
	Events.player_bomb.emit(bomb.id)
	_bomb_cooldown = 1.2
	if bomb.delivery == BombType.Delivery.ROCKET:
		model.recoil(3.0)
		Fx.muzzle_flash(model.muzzle, 2.0)
	else:
		aim = ground_target(aim)
	if game.host:
		game.use_bomb(self, model.muzzle.global_position, aim, bomb)
	else:
		Net.ask_bomb(bomb, model.muzzle.global_position, aim)


func on_hit(victim: Soldier) -> void:
	Events.hit_confirmed.emit(not victim.alive)


func take_damage(amount: float, source: Soldier, weapon: String) -> void:
	var before: float = hp
	super.take_damage(amount, source, weapon)
	if hp < before:
		_feel_hit(before - hp, weapon != "RADYASYON")


func _feel_hit(amount: float, sound: bool) -> void:
	Events.player_hurt.emit(amount)
	if sound:
		Sfx.play("hurt", -4.0)


func fall() -> void:
	_marker.visible = false
	touch_fire = false
	Events.player_died.emit()
	super.fall()


## Çok oyunculuda can kurucudan gelir; azaldıysa ekranı kızart.
func sync(pos: Vector3, p_yaw: float, p_pitch: float, p_hp: float, flags: int, p_lives: int, p_kills: int) -> void:
	var before: float = hp
	super.sync(pos, p_yaw, p_pitch, p_hp, flags, p_lives, p_kills)
	if alive and hp < before - 0.5:
		_feel_hit(before - hp, game.radiation_at(global_position) == 0.0)


func _process(delta: float) -> void:
	super._process(delta)
	if alive:
		visual.global_rotation.y = yaw
	var want_zoom: bool = alive and not game.menu_open and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not game.touch_mode
	_zoom = move_toward(_zoom, 1.0 if want_zoom else 0.0, delta * 6.0)
	_place_camera(delta)


func _place_camera(delta: float) -> void:
	var basis_: Basis = Basis.from_euler(Vector3(pitch, yaw, 0))
	_low_view = lerpf(_low_view, float(sliding > 0.0), 1.0 - exp(-delta * 10.0))
	var center: Vector3 = smooth_position() + Vector3.UP * (lerpf(1.85, 1.05, _low_view) if alive else 1.2)
	var pivot: Vector3 = center + basis_.x * lerpf(0.75, 0.6, _zoom)
	var back: float = lerpf(3.6, 1.7, _zoom) if alive else 6.0
	if is_inside_tree():
		pivot = center + (pivot - center) * _free_part(center, pivot - center)
		back *= _free_part(pivot, basis_.z * back)
	# Engele hızlı yaklaş, engel bitince yavaş uzaklaş: ani sıçrama olmaz
	_cam_back = lerpf(_cam_back, back, 1.0 - exp(-delta * (10.0 if back < _cam_back else 5.0)))
	var want: Vector3 = pivot + basis_.z * _cam_back + Vector3.UP * 0.25 * clampf(_cam_back / 1.7, 0.0, 1.0)
	model.visible = _cam_back > (0.9 if model.visible else 1.15)  # kamera çok yakınsa kafanın içi görünmesin
	camera.global_transform = Transform3D(basis_, want)
	camera.fov = lerpf(68.0, 46.0, _zoom) + _low_view * 9.0
	_shake_time -= delta
	if _shake_time > 0.0:
		var a: float = _shake * minf(1.0, _shake_time)
		camera.h_offset = randf_range(-a, a) * 0.35
		camera.v_offset = randf_range(-a, a) * 0.35
	else:
		_shake = 0.0
		camera.h_offset = 0.0
		camera.v_offset = 0.0


## Kameranın bu yönde yolun ne kadarını (0-1) duvara girmeden gidebileceği.
func _free_part(from: Vector3, motion: Vector3) -> float:
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = _cam_ball
	q.transform.origin = from
	q.motion = motion
	q.collision_mask = 1
	return get_world_3d().direct_space_state.cast_motion(q)[0]


## Hava saldırısı için yerdeki kırmızı hedef halkası.
func _make_marker() -> void:
	_marker = TargetMarker.create(GameData.bomb(&"medium").blast_radius * 0.6, "HEDEF ALANI:\nORTA NÜKLEER BOMBA")
	game.add_child(_marker)
	_marker.visible = false
