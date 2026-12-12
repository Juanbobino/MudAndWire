extends Node
## Development aid: writes the battlefield's SVG ground art to files, to check
## it against the original. godot --headless --path . res://tools/dump_art.tscn -- OUT_DIR
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	Game.new_game("classic", "line")
	var f := FileAccess.open(out.path_join("trench_original.svg"), FileAccess.WRITE)
	f.store_string(MapArt.trench_art_document(false))
	f.close()
	f = FileAccess.open(out.path_join("ground.svg"), FileAccess.WRITE)
	f.store_string(MapArt.ground_document(1.0, true))
	f.close()
	print("dumped")
	get_tree().quit()
