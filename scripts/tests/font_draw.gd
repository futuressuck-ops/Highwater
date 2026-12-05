extends Node2D

func _ready() -> void:
	var cam := Camera2D.new()
	cam.zoom = Vector2(2.5, 2.5)
	cam.position = Vector2(0, 0)
	add_child(cam)
	cam.make_current()


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	draw_rect(Rect2(-40, -40, 80, 80), Color(0.2, 0.7, 0.3))
	draw_circle(Vector2.ZERO, 8, Color(0.2, 0.4, 0.9))
	draw_string(font, Vector2(-50, -50), "HELLO11", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	draw_string(font, Vector2(-50, 30), "HELLO32", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color.YELLOW)
	var inv := 1.0 / 2.5
	draw_set_transform(Vector2(-20, -10), 0.0, Vector2(inv, inv))
	draw_string(font, Vector2.ZERO, "SCREEN16", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.2, 0.2))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _process(_delta: float) -> void:
	if Engine.get_process_frames() < 8:
		queue_redraw()
		return
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png("/tmp/fonttest.png")
	print("FONTTEST saved %dx%d" % [image.get_width(), image.get_height()])
	get_tree().quit(0)
