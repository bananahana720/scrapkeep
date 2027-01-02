extends RefCounted

# What the game does once for every picture, outside its steps. Each script's part of a picture is called from here
# for a while and timed. Then whole families are switched off and on again in turns in the same running game, which
# also takes away what they set off: that tells parts of a millisecond apart, which two separate starts never do.
# What a picture takes less while a thing is off is that thing's cost. The steps are timed apart and taken away.
# "work" ends where the engine begins to draw: scripts, the layout of the screen, animation, moving what is joined.

const BLOCK_S := 0.35
const SETTLE := 3
const LEAST := 4
const CALM_S := 20.0
const TIMED_PICTURES := 240
const TOOLS := "res://tools/"
const NOISE := "nothing, for the noise"

var _tree: SceneTree
var _steps: Callable
var _rounds: int
var _only: Array
var _switches: Dictionary[String, Callable] = {}
var _groups: Dictionary[String, Array] = {}
var _draw_began := 0


# `steps` says how many microseconds the steps took since it was asked last. `only` names the things to switch, or all.
func _init(tree: SceneTree, steps: Callable, rounds: int, only: Array) -> void:
	_tree = tree
	_steps = steps
	_rounds = rounds
	_only = only


func measure(standing: Callable) -> Dictionary:
	var waited := Time.get_ticks_msec()
	while int(standing.call()) > 2 and Time.get_ticks_msec() - waited < CALM_S * 1000.0:
		await _tree.process_frame
	_list()
	for name: String in _only:
		if name not in _switches:
			push_error("picture_parts: nothing here is called " + name)
	for name: String in _switches.keys():
		if not _only.is_empty() and name != NOISE and name not in _only:
			var _gone := _switches.erase(name)
	var _joined := RenderingServer.frame_pre_draw.connect(_note_draw)
	# Fewer steps before each picture, more pictures in the same time: only what is outside the steps counts here.
	var most := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	var scripts := await _time_scripts()
	var saved := {}
	var saved_work := {}
	var with_it: Array[float] = []
	var work: Array[float] = []
	for turn in _rounds:
		for name in _switches:
			# Every second turn the other way round, so that a fight that calms down favours neither.
			var on := await _block() if turn % 2 == 1 else Vector2.ZERO
			var back: Callable = _switches[name].call()
			var off := await _block()
			back.call()
			if turn % 2 == 0:
				on = await _block()
			with_it.append(on.x)
			work.append(on.y)
			saved[name] = saved.get(name, []) + [snappedf(on.x - off.x, 0.001)]
			saved_work[name] = saved_work.get(name, []) + [snappedf(on.y - off.y, 0.001)]
	Engine.max_physics_steps_per_frame = most
	RenderingServer.frame_pre_draw.disconnect(_note_draw)
	return {"standing": standing.call(), "outside_ms": _middle(with_it), "work_ms": _middle(work), "rounds": _rounds,
		"scripts_ms": scripts, "saved_ms": saved, "saved_work_ms": saved_work}


func _time_scripts() -> Dictionary[String, float]:
	var usec: Dictionary[String, float] = {}
	var back := _still(_groups.values().reduce(func(all: Array, some: Array) -> Array: return all + some, []))
	for picture in TIMED_PICTURES:
		await _tree.process_frame
		var delta := _tree.root.get_process_delta_time()
		for name in _groups:
			var from := Time.get_ticks_usec()
			for node: Variant in _groups[name]:
				if not is_instance_valid(node):
					continue
				var member: Node = node
				if member.can_process():
					var _said: Variant = member.call("_process", delta)
			usec[name] = usec.get(name, 0.0) + Time.get_ticks_usec() - from
	back.call()
	for name in usec:
		usec[name] = snappedf(usec[name] / TIMED_PICTURES / 1000.0, 0.001)
	return usec


func _note_draw() -> void:
	_draw_began = Time.get_ticks_usec()


func _list() -> void:
	var engine: Dictionary[String, Array] = {}
	var inner: Array = []
	for node in _tree.root.find_children("*", "", true, false):
		if node.is_processing_internal() and node.can_process():
			var kind := "engine: " + node.get_class()
			engine[kind] = engine.get(kind, []) + [node]
			inner.append(node)
		var script: Script = node.get_script()
		if script == null or not node.is_processing() or not node.can_process() or script.resource_path.begins_with(TOOLS):
			continue
		var name := script.resource_path.get_file().get_basename() if script.resource_path != "" else "scripts inside others"
		_groups[name] = _groups.get(name, []) + [node]
	var all: Array = []
	for name in _groups:
		all += _groups[name]
	var root := _tree.root
	var layers := root.find_children("*", "CanvasLayer", true, false).filter(_is_shown)
	_switches = {
		NOISE: _nothing,
		"ALL scripts of a picture": _still.bind(all),
		"ALL of the 3D picture": _held.bind([root], "disable_3d", true),
		"ALL drawn over the picture": _held.bind(layers, "visible", false),
		"ALL of the engine's own animation, particles and clocks": _inner_still.bind(inner),
		"ALL smoothing between steps": _held.bind([_tree], "physics_interpolation", false),
		"ALL of the above but the 3D picture": _together.bind([_still.bind(all), _inner_still.bind(inner),
			_held.bind(layers, "visible", false), _held.bind([_tree], "physics_interpolation", false)]),
		"shadows of the sun": _held.bind(root.find_children("*", "DirectionalLight3D", true, false).filter(_has_shadow), "shadow_enabled", false),
	}
	for layer: CanvasLayer in layers:
		_switches["layer: " + layer.name] = _held.bind([layer], "visible", false)
	for name in engine:
		_switches[name] = _inner_still.bind(engine[name])


static func _is_shown(layer: CanvasLayer) -> bool:
	return layer.visible


static func _has_shadow(sun: DirectionalLight3D) -> bool:
	return sun.shadow_enabled


static func _nothing() -> Callable:
	return func() -> void: pass


static func _still(nodes: Array) -> Callable:
	# A thing may leave the game meanwhile, and a freed one cannot be looked at.
	var stopped := nodes.filter(is_instance_valid).filter(func(node: Node) -> bool: return node.is_processing())
	for node: Node in stopped:
		node.set_process(false)
	return func() -> void:
		for node: Variant in stopped:
			if is_instance_valid(node):
				var member: Node = node
				member.set_process(true)


static func _inner_still(nodes: Array) -> Callable:
	var stopped := nodes.filter(is_instance_valid).filter(func(node: Node) -> bool: return node.is_processing_internal())
	for node: Node in stopped:
		node.set_process_internal(false)
	return func() -> void:
		for node: Variant in stopped:
			if is_instance_valid(node):
				var member: Node = node
				member.set_process_internal(true)


static func _together(switches: Array) -> Callable:
	var backs := switches.map(func(switch: Callable) -> Callable: return switch.call())
	return func() -> void:
		for back: Callable in backs:
			back.call()


static func _held(things: Array, property: String, value: Variant) -> Callable:
	var changed := things.filter(is_instance_valid)
	var before := changed.map(func(thing: Object) -> Variant: return thing.get(property))
	for thing: Object in changed:
		thing.set(property, value)
	return func() -> void:
		for i in changed.size():
			if is_instance_valid(changed[i]):
				var thing: Object = changed[i]
				thing.set(property, before[i])


# The mean times of a picture over a short while: all outside its steps, and the work before the drawing.
func _block() -> Vector2:
	for i in SETTLE:
		await _tree.process_frame
	var _before: int = _steps.call()
	var times: Array[float] = []
	var works: Array[float] = []
	var began := Time.get_ticks_usec()
	var last := began
	while times.size() < LEAST or last - began < BLOCK_S * 1000000.0:
		await _tree.process_frame
		var now := Time.get_ticks_usec()
		var steps: int = _steps.call()
		times.append((now - last - steps) / 1000.0)
		works.append((_draw_began - last) / 1000.0 if _draw_began > last else times[-1])
		last = now
	# The plain mean: many parts work only in every third picture or so, and a middle value would not see them.
	return Vector2(_mean(times), _mean(works))


static func _mean(times: Array[float]) -> float:
	return times.reduce(func(sum: float, ms: float) -> float: return sum + ms, 0.0) / times.size()


static func _middle(times: Array[float]) -> float:
	var sorted := times.duplicate()
	sorted.sort()
	return sorted[sorted.size() >> 1]
