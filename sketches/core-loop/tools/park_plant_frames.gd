extends SceneTree

# How long the main thread is held by a park's plants, for every park: built in one go, and placed over frames
# (the longest single frame, and how many frames there are). Both with models and sheets already loaded.
# godot --headless --path sketches/core-loop -s tools/park_plant_frames.gd

const Flora := preload("res://src/world/flora.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Terrain := preload("res://src/world/terrain.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var terrain = Terrain.new(Parks)
	terrain.build(world)
	for stage in range(1, terrain.maps.size() + 1):
		if stage > 1:
			terrain.use(stage - 1)
			terrain.prepare(stage)
			while not terrain.is_ready(stage):
				await process_frame
		terrain.use(stage)
		var map = terrain.maps[stage - 1]
		var ground: Callable = terrain.ground_callable(stage)
		for n in 30:
			await process_frame
		var holder := Node3D.new()
		world.add_child(holder)
		var from := Time.get_ticks_usec()
		Flora.build(holder, Flora.stands_for(map), ground, map.sky_below())
		var whole := Time.get_ticks_usec() - from
		holder.free()
		await process_frame
		holder = Node3D.new()
		world.add_child(holder)
		from = Time.get_ticks_usec()
		var plants: Node3D = Flora.build_over_frames(holder, map, ground, map.sky_below())
		var longest := Time.get_ticks_usec() - from
		var frames := 1
		if plants != null:
			plants.set_process(false)
			while not plants.planted():
				await process_frame
				from = Time.get_ticks_usec()
				plants._process(0.0)
				longest = maxi(longest, Time.get_ticks_usec() - from)
				frames += 1
		holder.free()
		print("park_plant_frames: %s in one go %.2f ms; over %d frames, longest %.2f ms" % [map.title, whole / 1000.0, frames, longest / 1000.0])
	quit()
