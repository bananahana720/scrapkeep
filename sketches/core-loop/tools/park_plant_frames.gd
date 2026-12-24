extends SceneTree

# What a park's plants cost the main thread, park by park, with models and sheets already loaded:
# the worst single frame of the work, the pieces it is made of, the longest of each kind; and
# terrain.use() on a park whose ground has only just become ready, against use() on one that is
# planted. A frame gives the plants 2 ms and finishes the piece it began.
# A flora.gd without build_over_frames does the whole park in one frame and is measured as that, so
# the same file gives the figure from before the work was spread.
# godot --headless --path sketches/core-loop -s tools/park_plant_frames.gd

const Flora := preload("res://src/world/flora.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Terrain := preload("res://src/world/terrain.gd")

const SLICE_MS := 2.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var script: Script = Flora		# asked by name, so the file also loads beside a flora.gd without the method
	var spread := script.get_script_method_list().any(func(method: Dictionary) -> bool: return method.name == "build_over_frames")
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
			var counts := spread and ahead != null
			var done: int = ahead.pieces_done() if counts else 0
			terrain.use(stage)
			var with_all: float = terrain.last_use_usec / 1000.0
			var in_use: int = (ahead.pieces_done() - done) if counts else 0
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
		if not spread:
			print("park_plant_frames: %s worst frame of plant work %.2f ms (in one go)" % [map.title, whole])
			continue
		await process_frame
		holder = Node3D.new()
		world.add_child(holder)
		from = Time.get_ticks_usec()
		var plants: Node = script.call("build_over_frames", holder, map, ground, map.sky_below())
		var start := (Time.get_ticks_usec() - from) / 1000.0
		var longest := {"start": start}
		var total := start
		var pieces := 0
		var frame := 0.0
		var worst := start
		var frames := 0
		if plants != null:
			plants.set_process(false)
			while true:
				var done: int = plants.pieces_done()
				from = Time.get_ticks_usec()
				var piece: String = plants.step()
				var ms := (Time.get_ticks_usec() - from) / 1000.0
				if piece == "":
					break
				var waiting: bool = plants.pieces_done() == done
				if not waiting:
					longest[piece] = maxf(longest.get(piece, 0.0), ms)
					total += ms
					pieces += 1
					frame += ms
					worst = maxf(worst, frame)
				if waiting or frame >= SLICE_MS:
					frame = 0.0
					frames += 1
					await process_frame
		holder.free()
		var kinds := longest.keys()
		kinds.sort_custom(func(a: String, b: String) -> bool: return longest[a] > longest[b])
		print("park_plant_frames: %s worst frame of plant work %.2f ms (in one go %.2f ms); %d pieces, %.2f ms in all, %d frames; longest of each: %s"
			% [map.title, worst, whole, pieces, total, frames,
				", ".join(kinds.map(func(kind: String) -> String: return "%s %.2f" % [kind, longest[kind]]))])
	quit()
