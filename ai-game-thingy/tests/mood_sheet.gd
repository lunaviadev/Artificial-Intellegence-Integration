extends Control
## Renders room.cam once per mood into media/mood_sheet.png (5 x 2 grid, scaled to fit 640x360).
##   godot --path ai-game-thingy res://tests/mood_sheet.tscn

func _ready() -> void:
	theme = Config.theme
	var bg := ColorRect.new()
	bg.color = Config.BG
	bg.size = get_viewport_rect().size
	add_child(bg)
	GS.slot = 2
	var i := 0
	for m in Art.EXPRESSIONS:
		var holder := Control.new()
		holder.position = Vector2(4 + (i % 5) * 127, 4 + (i / 5) * 178)
		holder.scale = Vector2(0.595, 0.595)
		add_child(holder)
		var cam := RoomCam.new()
		holder.add_child(cam)
		cam.say(m, m)
		var l := Label.new()
		l.text = m
		l.position = holder.position + Vector2(0, 104)
		l.add_theme_color_override("font_color", Config.ACID)
		add_child(l)
		i += 1
	for f in 40:
		await get_tree().process_frame
	var path := Config.output_dir("media").path_join("mood_sheet.png")
	get_viewport().get_texture().get_image().save_png(path)
	print("[Smoke] mood sheet -> ", path)
	get_tree().quit()
