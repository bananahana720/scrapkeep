extends SceneTree

const T := preload("res://tests/support/t.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const LayeredTextures := preload("res://src/core/layered_textures.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const WORKS := "user://layered_textures_test_works.bin"
const FOUNDRY := "res://assets/textures/surfaces/foundry_%s.webp"
const HOLD := LayeredTextures.HOLD_MS
const FRAMES := LayeredTextures.HOLD_FRAMES

# A layered texture that is freed soon after its upload crashes the graphics driver (Godot 4.7.2), so
# the keeper holds a dropped one for a while and hands it back to the next load that wants it.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("layered_textures_test")
	_reset()
	var used := _stack(4)
	var ref: WeakRef = weakref(used)
	LayeredTextures.keep("a", used)
	LayeredTextures.step(0, 0)
	LayeredTextures.step(HOLD * 10, FRAMES * 10)
	t.check("one in use stays, however long", LayeredTextures.again("a") == used)
	t.eq("and does not count as waiting", LayeredTextures.waiting_bytes(), 0)

	used = null
	LayeredTextures.step(HOLD * 10, FRAMES * 10)
	t.check("dropped, it is still there", ref.get_ref() != null)
	LayeredTextures.step(HOLD * 11 - 1, FRAMES * 20)
	t.check("and a moment before its time is up as well", ref.get_ref() != null)
	LayeredTextures.step(HOLD * 11, FRAMES * 11 - 1)
	t.check("a frozen game does not count as waiting", ref.get_ref() != null)
	LayeredTextures.step(HOLD * 11, FRAMES * 11)
	t.check("then it goes", ref.get_ref() == null)

	LayeredTextures.keep("b", _stack(4))
	LayeredTextures.step(0, 0)
	var back := LayeredTextures.again("b")
	t.check("a load that wants it again gets the same one", back != null)
	LayeredTextures.step(HOLD, FRAMES)
	back = null
	LayeredTextures.step(HOLD + 1, FRAMES + 1)
	LayeredTextures.step(HOLD * 2, FRAMES * 2)
	t.check("and its time starts again after that", LayeredTextures.again("b") != null)
	t.check("nobody gets one that was never kept", LayeredTextures.again("never") == null)

	_reset()
	LayeredTextures.keep("same", _stack(4))
	LayeredTextures.keep("same", _stack(4))
	LayeredTextures.step(0, 0)
	t.eq("two made at once under one name both wait", LayeredTextures.waiting_bytes(), 2 * LayeredTextures.bytes_of(_stack(4)))

	_reset()
	var second := _stack(4)
	LayeredTextures.keep("twice", _stack(4))
	LayeredTextures.keep("twice", second)
	LayeredTextures.step(0, 0)
	LayeredTextures.step(HOLD, FRAMES)
	t.eq("the first of that name has gone, the one in use has not", LayeredTextures.waiting_bytes(), 0)
	LayeredTextures.keep("twice", second)
	LayeredTextures.keep("twice", second)
	var gone: WeakRef = weakref(second)
	second = null
	LayeredTextures.step(HOLD + 1, FRAMES + 1)
	LayeredTextures.step(HOLD * 3, FRAMES * 3)
	t.check("handed in three times it still goes", gone.get_ref() == null)

	_reset()
	t.eq("a texture's size is what the card holds", LayeredTextures.bytes_of(_stack(4)), 4 * 4 * 2 * 4)
	var side := 2048
	var one := LayeredTextures.bytes_of(_stack(side))
	var fit := floori(float(LayeredTextures.WAITING_BYTES_EXPECTED) / one)
	var held: Array[WeakRef] = []
	for i in fit + 2:
		var big := _stack(side)
		held.append(weakref(big))
		LayeredTextures.keep("big%d" % i, big)
		big = null
		LayeredTextures.step(i, i)
	t.check("more may wait than expected, and none goes early for it", held.all(func(each: WeakRef) -> bool: return each.get_ref() != null))
	t.eq("that is counted once", LayeredTextures.times_over, 1)
	t.eq("and the most that waited is known", LayeredTextures.most_waiting, (fit + 2) * one)
	LayeredTextures.step(HOLD * 2, FRAMES * 2)
	t.check("each goes when its time is up", held.all(func(each: WeakRef) -> bool: return each.get_ref() == null))

	var before := LayeredTextures.now()
	for i in 3:
		await process_frame
	var _counted := t.check("frames go by without a window too, or nothing would ever go", LayeredTextures.now().y > before.y)

	await _read_by_the_loader(t)
	_reset()
	t.check("a pair of scans is dropped", not ResourceLoader.has_cached(FOUNDRY % "ah"))
	for path in LayeredTextures.WHOLE_RUN:
		BackgroundLoads.scan(path)
	LayeredTextures.step(0, 0)
	LayeredTextures.step(HOLD * 2, FRAMES * 2)
	LayeredTextures.step(HOLD * 4, FRAMES * 4)
	t.check("what scripts and materials bring along never goes", LayeredTextures.WHOLE_RUN.all(ResourceLoader.has_cached))
	t.eq("and does not count as waiting", LayeredTextures.waiting_bytes(), 0)

	_reset()
	var surface := WorldSurface.new()
	surface.load_park("park_dam", [])
	surface = null
	LayeredTextures.step(0, 0)
	t.check("a park given up before the next frame leaves its scans here", LayeredTextures.waiting_bytes() > 0)
	_reset()
	var looks := ParkTerrain.make_render(root, "Slot", "park_dam")
	var first: WeakRef = weakref(looks.assets)
	var on_card := 0
	for i in int(looks.assets.get_texture_count()):
		var look: Object = looks.assets.get_texture(i)
		on_card += look.albedo_texture.get_image().get_data_size() + look.normal_texture.get_image().get_data_size()
	t.check("ground looks count what their pictures hold", on_card > 0 and absf(ParkTerrain.looks_bytes(looks.assets) - on_card) < on_card * 0.01, "%d of %d" % [ParkTerrain.looks_bytes(looks.assets), on_card])
	ParkTerrain.dress_floor(looks, "park_pit")
	t.check("the ground looks a slot gives up are held", first.get_ref() != null and first.get_ref() != looks.assets)
	LayeredTextures.step(0, 0)
	t.check("and counted", LayeredTextures.waiting_bytes() > 0)
	looks.free()
	_reset()
	await _ground_places(t)
	_reset()
	_shared_by_content(t)
	t.eq("no script writes into a layered texture", _writers(), [] as Array[String])
	_reset()
	await _from_tasks(t)
	_reset()
	quit(t.verdict())


# A park that comes into the place of another gets new maps there, and Terrain3D frees the old ones at once.
func _ground_places(t: T) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.current = true
	var terrain := Terrain.new(ParkDefs)
	terrain.build(world)
	terrain.use(1)
	terrain.prepare(2)
	terrain.use(2)
	_reset()
	var young: Node3D = world.get_node("ParkRender1")
	var maps: RID = young.data.get_height_maps_rid()
	t.check("a park that was built has maps", maps.is_valid() and young.has_meta(ParkTerrain.UPLOADED))
	terrain.prepare(3)
	var drawn: Node3D = terrain.park_ground(3).terrain3d
	t.check("the park after a quick one gets a place of its own", drawn != young and drawn.name == &"ParkRender1", str(drawn.name))
	t.check("the maps of the quick one stay as they are", is_instance_valid(young) and young.data.get_height_maps_rid() == maps and not young.visible)
	LayeredTextures.step(0, 0)
	t.check("and are counted", LayeredTextures.waiting_bytes() >= ParkTerrain.MAPS_BYTES)
	LayeredTextures.step(HOLD - 1, FRAMES)
	await process_frame
	t.check("until their time is up", is_instance_valid(young))
	LayeredTextures.step(HOLD, FRAMES)
	await process_frame
	await process_frame
	t.check("then they go", not is_instance_valid(young))
	var rested: Node3D = world.get_node("ParkRender2")
	var long_ago := LayeredTextures.now() - Vector2i(HOLD, FRAMES)
	rested.set_meta(ParkTerrain.UPLOADED, long_ago)
	t.check("a place whose maps are old enough is used again", ParkTerrain.rested(rested, "park_sinkhole") == rested)
	rested.set_meta(ParkTerrain.UPLOADED, long_ago + Vector2i(0, 1))
	t.check("a frozen game does not make them older", ParkTerrain.rested(rested, "park_sinkhole") != rested)
	var pit: Node3D = world.get_node("ParkRender1")
	pit.set_meta(ParkTerrain.UPLOADED, LayeredTextures.now())
	var wanted := ParkTerrain.make_render(world, "Wanted", "park_pit")
	t.check("the ground of the Pit has looks of its own", _looks(wanted) != _looks(ParkTerrain.make_render(world, "Usual")))
	t.eq("a new place has the looks of its park from the start, so none are made for nothing", _looks(ParkTerrain.rested(pit, "park_pit")), _looks(wanted))
	world.free()


static func _looks(render: Node3D) -> Array:
	return range(render.assets.get_texture_count()).map(func(i: int) -> Array: return [render.assets.get_texture(i).name, render.assets.get_texture(i).albedo_color])


# Every way through BackgroundLoads leaves a scan here, also when whoever asked never takes it.
func _read_by_the_loader(t: T) -> void:
	_reset()
	var scan := BackgroundLoads.scan(FOUNDRY % "ah")
	t.eq("a compressed one counts one byte a pixel, and a third for its smaller copies", LayeredTextures.bytes_of(scan), 12 * floori(1024 * 1024 * 4 / 3.0))
	var first: WeakRef = weakref(scan)
	scan = null
	LayeredTextures.step(0, 0)
	t.eq("a scan read at once is held when it is dropped", LayeredTextures.waiting_bytes(), 12 * floori(1024 * 1024 * 4 / 3.0))
	t.check("and handed out again", BackgroundLoads.scan(FOUNDRY % "ah") == first.get_ref())
	_reset()
	for lanes: int in [0, 1]:
		for taken: bool in [true, false]:
			var how := "with %d lanes, %s" % [lanes, "taken" if taken else "given up"]
			BackgroundLoads.reset_for_tests(lanes)
			t.check("%s: nobody holds the scan yet" % how, not ResourceLoader.has_cached(FOUNDRY % "nr"))
			BackgroundLoads.request(FOUNDRY % "nr")
			while BackgroundLoads.status(FOUNDRY % "nr") == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await process_frame
			if taken:
				BackgroundLoads.take(FOUNDRY % "nr")
			else:
				BackgroundLoads.drop(FOUNDRY % "nr")
			t.check("%s: it is held" % how, LayeredTextures.again(FOUNDRY % "nr") != null)
			_reset()
	BackgroundLoads.reset_for_tests(1)
	BackgroundLoads.request(FOUNDRY % "nr")
	BackgroundLoads.drop(FOUNDRY % "nr")
	t.check("given up while it is read, it is held too", LayeredTextures.again(FOUNDRY % "nr") != null)
	_reset()
	BackgroundLoads.request(FOUNDRY % "nr")
	var early := BackgroundLoads.scan(FOUNDRY % "nr")
	t.check("wanted now while it is read, it is the same one", early != null and early == BackgroundLoads.take(FOUNDRY % "nr"))
	early = null
	BackgroundLoads.reset_for_tests()
	var files := WorldSurface.files("park_pit")
	t.check("nobody holds the scans of the Pit yet", files.size() == 2 and not files.any(ResourceLoader.has_cached))
	var ground := WorldSurface.new()
	ground.ask("park_pit")
	# Its asks come back empty, as they do when a load fails.
	files.map(BackgroundLoads.drop)
	ground.receive()
	t.check("a scan of the ground that did not arrive is read then", files.all(func(path: String) -> bool: return LayeredTextures.again(path) != null))
	ground = null
	_reset()
	BackgroundLoads.reset_for_tests()


# Two loads of one park share a texture only when it would come out the same.
func _shared_by_content(t: T) -> void:
	var first := _far(0)
	t.check("the far land made of the same pictures is one texture", _far(0) == first)
	t.check("one changed pixel makes another", _far(1) != first)
	t.check("the same pixels made at run time, without a file, are not", _far(0, "") != _far(0, ""))
	t.eq("every far land picture of the game has a file of its own", _far_pictures_without_file(), [] as Array[String])
	# All black, so 8 by 4 has the same bytes as 4 by 8, and L8 the same as R8.
	var plain := _name("near", 1, "a", 8, 4)
	t.eq("the same picture read twice has one name", _name("near", 1, "a", 8, 4), plain)
	t.check("the kind is in the name", _name("own", 1, "a", 8, 4) != plain)
	t.check("the count is in the name", _name("near", 2, "a", 8, 4) != plain)
	t.check("the file is in the name", _name("near", 1, "b", 8, 4) != plain)
	t.check("the shape is in the name", _name("near", 1, "a", 4, 8) != plain)
	t.check("the format is in the name", _name("near", 1, "a", 8, 4, Image.FORMAT_R8) != plain)
	t.check("the smaller copies are in the name", _name("near", 1, "a", 8, 4, Image.FORMAT_L8, true) != plain)
	var maps: Array[TextureLayered] = []
	for mark: int in [0, 0, 1]:
		_write_works(mark)
		maps.append(WorldSurface.works_map(WORKS))
	if t.check("works maps are read", null not in maps):
		t.eq("and know their place", maps[0].get_meta("rect"), Vector4(-3, 5, WorldSurface.WORKS_SIDE, WorldSurface.WORKS_SIDE))
		t.check("the same works file gives one texture", maps[1] == maps[0])
		t.check("a new bake of the same park gives another", maps[2] != maps[0])
	DirAccess.remove_absolute(WORKS)


func _name(kind: String, count: int, file: String, width: int, height: int, format := Image.FORMAT_L8, mipmaps := false) -> String:
	var picture := Image.create(width, height, mipmaps, format)
	picture.take_over_path("res://%s.webp" % file)
	var pictures: Array[Image] = []
	pictures.resize(count)
	pictures.fill(picture)
	return LayeredTextures.content_name(kind, pictures)


func _far(mark: int, file := "res://far_land_of_the_test.webp") -> TextureLayered:
	var picture := Image.create(8, 8, false, Image.FORMAT_RGB8)
	picture.set_pixel(7, 7, Color8(mark, mark, mark))
	picture.take_over_path(file)
	var into := {}
	FarLand.unpack({"near_maps": [picture, picture]}, into)
	return into["near_maps"]


func _far_pictures_without_file() -> Array[String]:
	var without: Array[String] = []
	var seen: Dictionary[String, bool] = {}
	for bundle in DirAccess.get_files_at(FarLand.DIR):
		if not bundle.ends_with(".tres"):
			continue
		var files: Dictionary = load(FarLand.DIR + bundle).get_meta("files")
		for key: String in files:
			if not key.ends_with("_maps") or key == "sky_maps":
				continue
			seen[key] = true
			for picture: Image in files[key]:
				if not FileAccess.file_exists(picture.resource_path + ".import"):
					without.append("%s %s" % [bundle, key])
	if seen.size() < 4:
		without.append("only %d kinds of far land pictures were read" % seen.size())
	return without


func _write_works(mark: int) -> void:
	var out := FileAccess.open_compressed(WORKS, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	out.store_float(-3.0)
	out.store_float(5.0)
	var texels := PackedByteArray()
	texels.resize(WorldSurface.WORKS_SIDE * WorldSurface.WORKS_SIDE * 4 * WorldSurface.WORKS_LAYERS)
	texels[texels.size() - 1] = mark
	out.store_buffer(texels)


func _writers() -> Array[String]:
	var found: Array[String] = []
	var folders: Array[String] = ["res://src"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(sub))
		for file in DirAccess.get_files_at(folder):
			var text := FileAccess.get_file_as_string(folder.path_join(file)) if file.ends_with(".gd") else ""
			if [".update_layer(", "texture_2d_update(", "texture_replace("].any(func(written: String) -> bool: return text.contains(written)):
				found.append(folder.path_join(file))
	return found


# Loading tasks hand textures in while the main thread steps.
func _from_tasks(t: T) -> void:
	var group := WorkerThreadPool.add_group_task(_keep_some, 64)
	var frame := 0
	while not WorkerThreadPool.is_group_task_completed(group):
		LayeredTextures.step(frame, frame)
		frame += 1
		await process_frame
	WorkerThreadPool.wait_for_group_task_completion(group)
	LayeredTextures.step(frame, frame)
	t.eq("64 tasks hand in one each and none is lost", LayeredTextures.waiting_bytes(), 64 * LayeredTextures.bytes_of(_stack(4)))


func _keep_some(i: int) -> void:
	LayeredTextures.keep("task%d" % i, _stack(4))


func _stack(side: int) -> Texture2DArray:
	var layers: Array[Image] = []
	for i in 2:
		layers.append(Image.create(side, side, false, Image.FORMAT_RGBA8))
	var stack := Texture2DArray.new()
	stack.create_from_images(layers)
	return stack


func _reset() -> void:
	LayeredTextures.reset_for_tests()
