class_name TargetMarker
extends Node3D
## Yerde parlayan kırmızı hedef halkaları ve yazısı.


static func create(radius: float, text: String) -> TargetMarker:
	var m: TargetMarker = TargetMarker.new()
	var k: MeshKit = MeshKit.new()
	var red: Color = Color(1.0, 0.16, 0.12)
	for r: float in [radius, radius * 0.3]:
		k.lathe("emit", Vector3.ZERO, PackedVector2Array([Vector2(r - 0.22, 0.1), Vector2(r, 0.1)]), 64, red)
		k.lathe("emit", Vector3.ZERO, PackedVector2Array([Vector2(r, 0.5), Vector2(r, 0.4)]), 64, red)
	for i: int in 4:
		var a: float = i * PI / 2
		k.box("emit", Vector3(sin(a) * radius * 0.65, 0.1, cos(a) * radius * 0.65), Vector3(0.14, 0.02, radius * 0.5), red, 0.0, Vector3(0, a, 0))
	k.cyl("emit", Vector3(0, 2.0, 0), 0.05, 4.0, red)
	var mi: MeshInstance3D = k.node()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(mi)
	var l: Label3D = Label3D.new()
	l.text = text
	l.font_size = 44
	l.outline_size = 14
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.no_depth_test = true
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 8.0
	m.add_child(l)
	return m


func _process(_delta: float) -> void:
	get_child(0).scale = Vector3.ONE * (1.0 + sin(Time.get_ticks_msec() * 0.006) * 0.03)
