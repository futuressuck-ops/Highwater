extends SceneTree

func _init() -> void:
	var node: Node2D = load("res://scripts/tests/font_draw.gd").new()
	root.add_child(node)
