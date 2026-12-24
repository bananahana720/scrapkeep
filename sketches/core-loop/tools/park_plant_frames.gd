extends SceneTree

# What a park's plants cost the main thread, park by park, with models and sheets already loaded:
# one build of the whole park; the pieces of the same work placed over frames, the longest of each
# kind; and terrain.use() on a park whose ground has only just become ready, against use() on one
# that is planted. A frame gives the plants 2 ms and finishes the piece it began.
# godot --headless --path sketches/core-loop -s tools/park_plant_frames.gd

const Flora := preload("res://src/world/flora.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Terrain := preload("res://src/world/terrain.gd")

const SLICE_MS := 2.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var terrain = Terrain.new(Parks)
	terrain.build(world)
	for stage in range(1, terrain.maps.size() + 1):
		var map = terrain.maps[stage - 1]
		if stage > 1:
			terrain.use(stage - 1)
			terrain.prepare(stage)
			while not terrain.is_ready(stage):
				await process_frame
			var ahead: Node = terrain.geometry_root(stage).get_node_or_null("Flora")
			var done: int = ahead.pieces_done() if ahead != null else 0
			terrain.use(stage)
			var with_all: float = terrain.last_use_usec / 1000.0
			var in_use: int = (ahead.pieces_done() - done) if ahead != null else 0
			for n in 30:
				await process_frame
			terrain.use(stage - 1)
			for n in 30:
				await process_frame
			terrain.use(stage)
			print("park_plant_frames: %s use() just as the ground is ready %.2f ms (%d pieces in it), use() on a planted park %.2f ms"
				% [map.title, with_all, in_use, terrain.last_use_usec / 1000.0])
		for n in 30:
			await process_frame
		var ground: Callable = terrain.ground_callable(stage)
		var holder := Node3D.new()
		world.add_child(holder)
		var from := Time.get_ticks_usec()
		Flora.build(holder, Flora.stands_for(map), ground, map.sky_below())
		var whole := (Time.get_ticks_usec() - from) / 1000.0
		holder.free()
		await process_frame
		holder = Node3D.new()
		world.add_child(holder)
		from = Time.get_ticks_usec()
		var plants: Node = Flora.build_over_frames(holder, map, ground, map.sky_below())
		var start := (Time.get_ticks_usec() - from) / 1000.0
		var longest := {"start": start}
		var total := start
		var pieces := 0
		if plants != null:
			plants.set_process(false)
			while true:
				var done: int = plants.pieces_done()
				from = Time.get_ticks_usec()
				var piece: String = plants.step()
				var ms := (Time.get_ticks_usec() - from) / 1000.0
				if piece == "":
					break
				if plants.pieces_done() == done:
					await process_frame		# it waits for a file
					continue
				longest[piece] = maxf(longest.get(piece, 0.0), ms)
				total += ms
				pieces += 1
		holder.free()
		var kinds := longest.keys()
		kinds.sort_custom(func(a: String, b: String) -> bool: return longest[a] > longest[b])
		print("park_plant_frames: %s in one go %.2f ms; %d pieces, %.2f ms in all, about %d frames; longest of each: %s"
			% [map.title, whole, pieces, total, ceili(total / SLICE_MS),
				", ".join(kinds.map(func(kind: String) -> String: return "%s %.2f" % [kind, longest[kind]]))])
	quit()
