extends Node
## Geliştirici aracı: kutunun yolladığı bir maç anını web oyununun çizimiyle resme döker (iki görüntü yan yana konur).
## godot --path . --rendering-driver opengl3 res://tests/kutu_kiyas.tscn -- <s0.bin ... klasörü>


func _ready() -> void:
	GameData.persist = false
	var dir: String = OS.get_cmdline_user_args()[0]
	BoxMatch.targets = ["127.0.0.1:9"]
	for k: int in 7:
		var p: PackedByteArray = FileAccess.get_file_as_bytes("%s/s%d.bin" % [dir, k])
		var g: BoxMatch = (load("res://scenes/box.tscn") as PackedScene).instantiate()
		add_child(g)
		g.linked = true
		for i: int in 14:
			g._socket = null
			g._retry = 99.0
			g.read_state(p)
			g.message_left = 0.0
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/g%d.png" % [dir, k])
		g.queue_free()
		await get_tree().process_frame
	get_tree().quit()
