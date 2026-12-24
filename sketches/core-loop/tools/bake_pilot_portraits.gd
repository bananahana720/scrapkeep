extends SceneTree

# Run with a drawing Godot after changing a pilot or its shell. Pilot ids after -- bake only those.
const ClassDef := preload("res://src/core/class_def.gd")
const Preview := preload("res://src/ui/class_preview.gd")
const Heroes := preload("res://src/presentation/hero_assets.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const DIR := "res://assets/ui/pilots/"
const SIZE := Vector2(640, 460)


static func sources(id: String) -> Dictionary:
	var painter := Heroes.previewing()
	var paths: Array = painter.shell_warm_paths_for(id)
	if CraftBall.worn(painter.ball_look(), id):
		paths.erase(CraftBall.TURN_KIT)  # nobody has bought a turn on the card
	else:
		paths.append(Heroes.PILOTS[id])
	painter.free()
	var hashes := {}
	for path in paths:
		hashes[path] = FileAccess.get_sha256(path)
	return hashes


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Portraits need a rendering device")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var only := OS.get_cmdline_user_args()
	var records: Dictionary = {} if only.is_empty() else JSON.parse_string(FileAccess.get_file_as_string(DIR + "sources.json"))
	for pilot in ClassDef.all():
		if not only.is_empty() and not only.has(pilot.id):
			continue
		var shot := Preview.new(pilot, SIZE)
		root.add_child(shot)
		if not shot.pose_for_portrait():
			push_error("Missing seated pilot or shell for " + pilot.id)
			quit(1)
			return
		for frame in 6:
			await RenderingServer.frame_post_draw
		var picture := shot.portrait_image()
		var path: String = DIR + pilot.id + ".png"
		if picture == null or picture.is_empty() or picture.save_png(path) != OK:
			push_error("Could not render " + path)
			quit(1)
			return
		records[pilot.id] = {"models": sources(pilot.id), "image": FileAccess.get_sha256(path)}
		print("Baked ", path)
		shot.free()
	var file := FileAccess.open(DIR + "sources.json", FileAccess.WRITE)
	file.store_line(JSON.stringify(records, "\t"))
	file.close()
	quit()
