extends Node

# A game started with -- --self-play --self-play-script=res://tools/export_probe.gd says here what it finds, and ends.
# scripts/export-pack-check.mjs compares the lines of the source with those of an exported program: they must be the same.
# An exported program runs another engine than the editor, without some of its parts, and reads packed files.

const ContentRegistry := preload("res://src/core/content_registry.gd")
const FONT := "res://assets/fonts/NotoSans-Bold.ttf"
const Audio := preload("res://src/presentation/audio.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
# The music stands beside the program, and an export cuts the one file of materials into many (scripts/lib/split-materials.mjs).
const SKIPPED: Array[String] = ["res://assets/music_ace", "res://assets/generated/code_materials", "res://src/dev"]
const WORDS: Array[String] = ["Throw the half-wrecked machine at the over-sized gate—now, or a/b", "Don’t stop… 50 % of it: up-and-over"]

var game: Node


func _ready() -> void:
	_wraps()
	_sounds()
	_tables()
	_loads()
	_engine()
	await _camp()
	print("PROBE END")
	get_tree().quit()


func _wraps() -> void:
	var font: Font = load(FONT)
	for words in WORDS:
		for width: int in [60, 90, 130, 200]:
			var text := TextParagraph.new()
			text.width = width
			var _added := text.add_string(words, font, 16)
			var lines: Array[String] = []
			for i in text.get_line_count():
				var at := text.get_line_range(i)
				lines.append(words.substr(at.x, at.y - at.x))
			print("PROBE wrap %d %s" % [width, "|".join(lines)])


func _sounds() -> void:
	for id: String in SfxBank.LOOPED:
		var loop := SfxBank.loop_stream(id)
		print("PROBE loop %s %.3f s" % [id, float(loop.loop_end) / loop.mix_rate])
	var ids := {}
	for id: String in Audio.sound_ids() + SfxBank.FILE_SOUNDS.keys() + SfxBank.EVENT_CUES + SfxBank.STINGER_BEATS.keys():
		ids[id] = true
	for id: String in ids:
		print("PROBE sound %s %d samples" % [id, SfxBank.samples(id).size()])


func _tables() -> void:
	var tables := ContentRegistry.snapshot()
	for table: String in tables:
		print("PROBE table %s %s" % [table, JSON.stringify(tables[table], "", true, true).sha256_text()])


# A resource the source opens must open here. Scripts that the presets leave out are named by the pack check.
func _loads() -> void:
	var kinds := {}
	var folders: Array[String] = ["res://src", "res://assets"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		if folder in SKIPPED:
			continue
		for file in ResourceLoader.list_directory(folder):
			if file.ends_with("/"):
				folders.append(folder.path_join(file.trim_suffix("/")))
			elif file.get_extension() in ["gd", "tres", "res", "tscn", "gdshader"]:
				var kind := file.get_extension()
				var path := folder.path_join(file)
				var opened := load(path)
				if opened == null or (opened is GDScript and not (opened as GDScript).can_instantiate() and not (opened as GDScript).is_abstract()):
					print("PROBE unopened %s" % path)
				elif path != "res://assets/generated/code_materials.tres":
					kinds[kind] = int(kinds.get(kind, 0)) + 1
	kinds.sort()
	print("PROBE opened %s" % kinds)


func _engine() -> void:
	for type: String in ["HordeStepperNative", "Terrain3D", "ImporterMesh"]:
		print("PROBE class %s %s" % [type, ClassDB.class_exists(type)])
	var ball := SphereMesh.new()
	var mesh := ImporterMesh.new()
	mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, ball.get_mesh_arrays())
	mesh.generate_lods(60.0, 0.0, [])
	print("PROBE detail levels %d" % mesh.get_surface_lod_count(0))


# Camp is opened and each of its stations pressed, as a player does, and every text on the screen counts its lines.
func _camp() -> void:
	for frame in 3000:
		if game.call("gameplay_ready"):
			break
		await get_tree().process_frame
	var screens: Node = game.get("screens")
	var hub: Node = game.get("camp_hub")
	var player: Node = game.get("player")
	for frame in 3000:
		if screens.call("walk_live"):
			break
		if frame % 60 == 0:
			var _opened: Variant = screens.call("toggle_camp")
		await get_tree().process_frame
	print("PROBE camp open %s" % screens.call("walk_live"))
	for id: String in hub.call("zone_ids"):
		if id == "gate":  # It leaves Camp for a run.
			continue
		var _moved: Variant = player.call("reset_to", hub.call("zone_position", id))
		for step in 30:
			await get_tree().physics_frame
		var pressed: bool = hub.call("press_station", id)
		for frame in 30:
			await get_tree().process_frame
		print("PROBE camp %s pressed %s, texts %s" % [id, pressed, _texts()])
		for tries in 5:
			if screens.call("walk_live"):
				break
			_escape()
			for frame in 20:
				await get_tree().process_frame


func _texts() -> String:
	var lines: Array[String] = []
	for node: Node in get_tree().root.find_children("*", "Label", true, false):
		var label := node as Label
		if label.is_visible_in_tree():
			lines.append("%d %s" % [label.get_line_count(), JSON.stringify(label.text)])
	lines.sort()
	return ", ".join(lines)


func _escape() -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.physical_keycode = KEY_ESCAPE
		key.pressed = pressed
		Input.parse_input_event(key)
