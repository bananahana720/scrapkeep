extends SceneTree
# smoke: solo timeout=900s (six parks, one after the other)
# Loading prepares all that is ever seen through: the machines of a park with the marks of frost, sparks, slag and stagger
# on them, its Warden, its masts and pit props, and the hulls of the bosses. In all six parks everything opens at once
# while the machines fight and carry each mark in turn, while the Warden charges, pulses, staggers and loses its chunks,
# and while the boss goes through its phases. No engine text and no mesh layout may turn up that was not prepared.
# A text is the engine's own shader of a paint, so this works headless, where the text itself stays empty.
# Plants: -- --plant=cold (nothing is prepared), --plant=once (a boss that comes later is not),
# --plant=dark (the light is not switched over), --plant=glaze (the glaze of frost is left out).
# -- --park=2 runs that park alone.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const OpenedPaint := preload("res://src/combat/opened_paint.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMachines := preload("res://src/world/park_machines.gd")
const MARKS := {"frost": ["FrostRimeCollar", "FrostRimGlaze"], "arc": ["GalvanicSparks", "ArcFilaments"],
	"slag": ["SlagMoltenSeams", "ExposedTargetChevron", "SlagHeatWisp"], "stagger": ["StaggerFractureChevron"]}
const FAR := 9000.0
const WIDE := 5000.0
const PARKS := 6
# So many pictures a live machine may wait for the text of its paint.
const PATIENCE := 30

var _t := T.new("clear_view_park_warm_test")
var _game
var _bake
# Each body is looked at along a line of its own, or only what stands behind the ball would open.
var _covers := {}
# The looks prepared for this park, and those that turned up without it.
var _warm := {}
var _cold := {}
var _seen := {}
# Which parts were open, by name.
var _names := {}
# What the machines prepared once holds for the whole run, as in the game.
var _warm_kinds := {}
var _stood := {}
var _machines: Array = []
var _holders: Array = []
var _looks_for_hulls := true
var _pictures := 0
var _looked_at := 0
# Those that never got their text: at loading nobody asks twice.
var _silent: Array[String] = []
var _waits := {}
# Pictures in which something was judged, and nothing waited to be prepared.
var _judged := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	# The parks as they are played: their own masts, pit props and ore heaps open too.
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _go(0.3)
	_game.run.set_max_hp(99999.0)
	_bake = _game.ctx.root.get_node("BakeWarm")
	for park in range(1, PARKS + 1):
		if _wanted(park):
			await _park(park)
	_t.check("a park was looked at", _looked_at > 0)
	_uncover()
	_game.free()
	quit(_t.verdict())


func _wanted(park: int) -> bool:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--park="):
			return int(word.trim_prefix("--park=")) == park
	return true


func _park(park: int) -> void:
	_looked_at += 1
	_looks_for_hulls = true
	_forget()
	_game.flow.enter_stage(park, Vector3.ZERO, false)
	await _arrive(park)
	var kinds: Array = await _stand_machines(park)
	_game.flow.wake_warden()
	if not T.plant_active("--plant=cold"):
		var marks: Node3D = _bake.stand_marks_open()
		marks.set_meta("since", _pictures)
		_holders.append(marks)
	await _go(1.0)
	var warden: Node3D = _game.flow.warden
	_t.check("park %d has its Warden" % park, is_instance_valid(warden))
	if is_instance_valid(warden):
		await _fight(warden)
		_report("park %d, Warden and park" % park)
	await _machines_of(park, kinds)
	if park % 2 == 0:
		_forget()
		_game.flow.enter_boss(Vector3.ZERO)
		await _go(1.5)
		for phase in [2, 3]:
			_game.ctx.boss.jump_to_phase(phase)
			await _go(1.2)
		_report("world %d, boss" % (park / 2))


func _arrive(park: int) -> void:
	var terrain = _game.ctx.terrain
	for i in 6000:
		if terrain.rows_ready(park) and terrain.is_ready(park) and _game.flow.state_name() == "stage":
			break
		await physics_frame
	var hulls := get_nodes_in_group(Cover.HULL_GROUP)
	_t.check("park %d is there, with its own hulls" % park, terrain.is_ready(park) and not hulls.is_empty(), "%d hulls" % hulls.size())


# As at loading: each machine of the park stands once, before anything fights.
func _stand_machines(park: int) -> Array:
	var kinds: Array = ParkMachines.kinds(ParkDefs.DEFS[park - 1], ParkDefs, "brindle" if park == 2 else ("waking" if park == 4 else ""))
	kinds = kinds.filter(func(kind): return not _stood.has(kind) and BakeWarm.kit_of(kind) != null)
	for kind: String in kinds:
		_stood[kind] = true
		if T.plant_active("--plant=cold"):
			continue
		var holder := BakeWarm.spawn_view(BakeWarm.kit_of(kind), _game.ctx.root, _game.player, _game.combat.ground, kind)
		await _go(0.05)
		BakeWarm.glow_warm(holder)
		BakeWarm.open_warm(holder)
		await _go(0.05)
		for copy: GeometryInstance3D in holder.find_children("*Open", "GeometryInstance3D", true, false):
			_read(copy, _worn_by.bind(copy), _warm_kinds)
		holder.free()
	# Loading is over: what already lives in the park is judged from here on.
	_cold.clear()
	_seen.clear()
	return kinds


# Then each comes to life beside the ball and fights. One carries each mark.
func _machines_of(park: int, kinds: Array) -> void:
	# The Warden is still there, and what was prepared for it still holds.
	_cold.clear()
	_seen.clear()
	_names.clear()
	var ball: Vector3 = _game.player.shown_position()
	for i in kinds.size():
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / maxi(kinds.size(), 1)) * 14.0
		var body: Node3D = _game.combat.spawn_enemy(kinds[i], _game.ctx.terrain.drop_point(ball.x + way.x, ball.z + way.z, 1.8))
		if body != null:
			_machines.append(body)
	var bearer: Node3D = _game.combat.spawn_enemy("miniboss", _game.ctx.terrain.drop_point(ball.x + 9.0, ball.z, 3.6))
	bearer.process_mode = Node.PROCESS_MODE_DISABLED
	_machines.append(bearer)
	for mark: String in MARKS:
		for i in 6:
			bearer.global_position = _game.player.shown_position() + Vector3(7.0, 2.0, 0.0)
			bearer.set_diegetic_statuses({mark: true})
			await _go(0.05)
	bearer.set_diegetic_statuses({})
	var missing := []
	for mark: String in MARKS:
		missing.append_array(MARKS[mark].filter(func(part): return not _names.has(part)))
	_t.check("park %d: each mark was seen open" % park, missing.is_empty(), "missing: %s" % [missing])
	await _go(5.0)
	for body: Variant in _machines:
		if is_instance_valid(body):
			_game.combat.strike(body, "ram", 6.0)
	await _go(0.6)
	_report("park %d, %d new machines with their marks" % [park, kinds.size()])
	for body: Variant in _machines:
		if is_instance_valid(body):
			body.queue_free()
	_machines.clear()
	await physics_frame


func _worn_by(slot: int, _paint: Material, copy: GeometryInstance3D) -> Material:
	return copy.material_override if copy.material_override != null or copy is MultiMeshInstance3D else (copy as MeshInstance3D).get_surface_override_material(slot)


func _fight(warden: Node3D) -> void:
	# Beside it, on its own level: a real park has pits and roofs round it.
	var beside := Vector3.INF
	for i in 24:
		var at := warden.global_position + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0) * (10.0 + 4.0 * (i / 8))
		var drop: Vector3 = _game.ctx.terrain.drop_point(at.x, at.z, 1.2)
		if not beside.is_finite() or absf(drop.y - warden.global_position.y) < absf(beside.y - warden.global_position.y) - 1.0:
			beside = drop
	_game.player.reset_to(beside)
	# It comes to its charge by itself, and the pulse lands.
	var charged := false
	for i in 16:
		await _go(0.5)
		if _game.player.shown_position().distance_to(beside) > 12.0:
			_game.player.reset_to(beside)
		charged = charged or warden.is_charging()
		if charged and not warden.is_charging():
			break
	# The winch, the pump and the pit are a fight of their own, and he only charges when it lets him.
	var own_fight: bool = warden.mount_driver != null
	_t.check("the Warden charges and pulses, or runs his own fight", own_fight or (charged and not warden.is_charging()),
		"%s, own fight: %s, charged: %s" % [warden.state_name(), own_fight, charged])
	for chunk in 4:
		if not is_instance_valid(warden) or warden.is_dead():
			break
		warden.apply_posture_hit({"gain": 1000.0})
		await _go(0.2)
		warden.apply_posture_hit({"shatter": true, "dealt": 0.0})
		await _go(0.6)
	await _go(0.6)


func _go(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		if _bake != null:
			_look()


func _uncover() -> void:
	for cover in _covers.values():
		cover.clear()
	_covers.clear()


func _forget() -> void:
	_warm.clear()
	_cold.clear()
	_seen.clear()
	_uncover()


# One picture: what is owed is prepared, as the clock of the warm-up does it, then everything is opened.
func _look() -> void:
	_pictures += 1
	for holder: Node3D in _holders.duplicate():
		if _pictures - int(holder.get_meta("since")) >= 3:
			for copy: GeometryInstance3D in holder.get_children():
				_read(copy, _worn_by.bind(copy), _warm)
			# Another mark may share its text, so the text itself is taken out, not only the glaze.
			if T.plant_active("--plant=glaze"):
				for copy: GeometryInstance3D in holder.get_children():
					if copy.name.begins_with("frost_glaze"):
						var glaze := {}
						_read(copy, _worn_by.bind(copy), glaze)
						for look in glaze:
							_warm.erase(look)
			_holders.erase(holder)
			holder.free()
	if _looks_for_hulls and not T.plant_active("--plant=cold"):
		while not _bake.hulls_to_open().is_empty():
			var holder: Node3D = _bake.stand_hulls_open()
			holder.set_meta("since", _pictures)
			if T.plant_active("--plant=dark"):
				for copy in holder.get_children():
					if copy.name.contains("Switched"):
						copy.free()
			_holders.append(holder)
			if T.plant_active("--plant=once"):
				_looks_for_hulls = false
	var warden: Variant = _game.flow.warden
	var bodies: Array = _game.combat.spatial_hash.all().filter(func(body): return is_instance_valid(body) and body is Enemy)
	if is_instance_valid(warden) and warden not in bodies:
		bodies.append(warden)
	var hulls := get_nodes_in_group(Cover.HULL_GROUP)
	var looks := [[0, _game.player.shown_position(), [], hulls]]
	for body: Node3D in bodies:
		looks.append([body.get_instance_id(), body.global_position, [body], body.hull_parts()])
	for id: int in _covers.keys():
		if id != 0 and not is_instance_id_valid(id):
			_covers.erase(id)
	for look: Array in looks:
		var cover: Cover = _covers.get_or_add(look[0], Cover.new())
		cover.present(look[2], look[1] + Vector3(0, 0, FAR), look[1] - Vector3(0, 0, FAR), WIDE, hulls if look[0] == 0 else [])
	# What was just prepared is read three pictures later. Until then nothing is judged.
	if not _holders.is_empty():
		return
	_judged += 1
	for look: Array in looks:
		var cover: Cover = _covers[look[0]]
		for part: Variant in look[3]:
			if is_instance_valid(part) and cover.covers(part):
				_names[String(part.name)] = true
				_read(part, func(_slot, paint): return cover.coat_of(paint), _seen)
	for look: String in _seen:
		if not _warm.has(look) and not _warm_kinds.has(look):
			if not _cold.has(look) and "--tell" in OS.get_cmdline_user_args():
				var like := (_warm_kinds.keys() + _warm.keys()).filter(func(key): return _warm_kinds.get(key, _warm.get(key, "")).begins_with(_seen[look].get_slice(" in", 0)))
				print("TELL %s: %s | prepared for that part: %s" % [_seen[look], look, like])
			_cold[look] = _seen[look]


# The part's shape and the engine's text of each paint on it.
func _read(part: GeometryInstance3D, coat_for: Callable, into: Dictionary) -> void:
	var many := part as MultiMeshInstance3D
	var mesh: Mesh = many.multimesh.mesh if many != null else (part as MeshInstance3D).mesh
	for slot in mesh.get_surface_count():
		var own: Material = part.material_override
		if own == null:
			own = mesh.surface_get_material(slot) if many != null else (part as MeshInstance3D).get_active_material(slot)
		var coat: ShaderMaterial = coat_for.call(slot, own)
		if coat == null or coat.has_meta(&"asked"):
			continue
		var text := OpenedPaint.text_from(coat)
		# Worn metal has no such text. A paint has, but one that is new this very picture gets its answer when asked again.
		if coat.has_meta(&"text") and not text.is_valid():
			var part_name := "%s in %s" % [part.name, own.resource_name]
			if is_same(into, _seen):
				_waits[coat] = int(_waits.get(coat, 0)) + 1
				if _waits[coat] == PATIENCE:
					_silent.append("live " + part_name)
			else:
				_silent.append("prepared " + part_name)
			continue
		var pass_two := (coat.next_pass as ShaderMaterial).shader.get_instance_id() if coat.next_pass is ShaderMaterial else 0
		var layout := (mesh as ArrayMesh).surface_get_format(slot) if mesh is ArrayMesh else -1
		into["%s layout %d text %s then %d" % ["many" if many != null else "one", layout,
			text.get_id() if text.is_valid() else coat.shader.get_instance_id(), pass_two]] = "%s in %s" % [part.name, own.resource_name]


func _report(label: String) -> void:
	_t.check("%s: %d looks opened, none unprepared" % [label, _seen.size()], not _seen.is_empty() and _cold.is_empty(),
		"%d not prepared: %s" % [_cold.size(), "; ".join(_cold.values().slice(0, 6))])
	_t.check("%s: every paint got its text" % label, _silent.is_empty(), "%d did not: %s" % [_silent.size(), "; ".join(_silent.slice(0, 6))])
	_silent.clear()
	_waits.clear()
	print("%s, in %d pictures: %s" % [label, _judged, ", ".join(_seen.values())])
	_judged = 0
