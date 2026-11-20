extends Node
## Renders one ending screen and saves a screenshot (checks the overlay draws above everything).
##   godot --path ai-game-thingy res://tests/ending_probe.tscn

func _ready() -> void:
	get_tree().root.set_meta("test_mode", true)
	var desk: Node = load("res://scenes/main.tscn").instantiate()
	add_child(desk)
	await get_tree().process_frame
	GS.player_name = "June"
	desk.overlays.show_ending("quiet_life", "i'm not gonna be mad again am i?\nok. ok. i love you", ["quiet_life", "indie_darling"])
	for i in 20:
		await get_tree().process_frame
	print("[Smoke] overlay children: %d visible=%s size=%s z=%d index=%d/%d" % [desk.overlays.get_child_count(), desk.overlays.visible, desk.overlays.size, desk.overlays.z_index, desk.overlays.get_index(), desk.get_child_count()])
	get_viewport().get_texture().get_image().save_png(Config.output_dir("media").path_join("ending_probe.png"))
	get_tree().quit()
