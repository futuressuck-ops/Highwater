extends SceneTree

func _init() -> void:
	print("fallback=", ThemeDB.fallback_font)
	var theme := ThemeDB.get_default_theme()
	print("theme=", theme)
	if theme != null:
		print("default_font=", theme.default_font)
		print("default_font_size=", theme.default_font_size)
	quit(0)
