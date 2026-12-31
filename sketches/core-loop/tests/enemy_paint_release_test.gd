extends SceneTree
# guards: src/combat/laid_part.gd _paint
# smoke: timeout=240s fixed-fps=60
# A drawn node lets go of its surface paint before the renderer lets go of the node. When nobody else holds
# that paint, the renderer looks up a freed one and prints `Parameter "material" is null`.
# Whether the line comes hangs on what else was freed that moment, so this also asks who holds each paint.
# Every kind is built, hit, seen through, beaten and freed here.
# Plant: -- --plant=built (each living machine wears a paint that nobody else holds when it is looked at)
# or --plant=wreck (each wreck does).

const Cover := preload("res://src/combat/horde_cover.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Roster := preload("res://src/combat/roster.gd")
const T := preload("res://tests/support/t.gd")
const BALL_RADIUS := 1.0


class PaintLog extends Logger:
	var lines := 0

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if "\"material\" is null" in code + rationale:
			lines += 1


var t := T.new("enemy_paint_release_test")
var game
var at := Vector3.ZERO
var paint_log := PaintLog.new()
var cover := Cover.new()
var counted := 0
var _asking := 0
var stages := PackedStringArray()


func _initialize() -> void:
	OS.add_logger(paint_log)
	_run.call_deferred()


func _run() -> void:
	# The log is fed the engine's wording. A real one would fail the test in the runner.
	paint_log._log_error("material_free", "", 0, "Parameter \"material\" is null.", "", false, 0, [] as Array[ScriptBacktrace])
	t.eq("the log knows the engine's line", paint_log.lines, 1)
	_measure_asking()
	# Headless seats no moving rig by itself.
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.world.director.paused = true
	await _ticks(30)
	_settle()
	counted = paint_log.lines
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	at = game.ctx.terrain.drop_point(spawn.x + 24.0, spawn.z, 1.5)
	var opened := 0
	var pieces := 0
	var kinds: Array = Roster.ROWS.keys() + Rogue.ROWS.keys()
	for kind: String in kinds:
		var seen := await _life(kind)
		opened += int(seen.x > 0)
		pieces += int(seen.y > 0)
	t.check("machines were seen through", opened * 2 > kinds.size(), "%d of %d" % [opened, kinds.size()])
	t.check("beaten machines left a wreck", pieces * 2 > kinds.size(), "%d of %d" % [pieces, kinds.size()])
	game.free()
	_settle()
	t.eq("the game closes without it", paint_log.lines, counted)
	OS.remove_logger(paint_log)
	quit(t.verdict())


# The surfaces of this body whose paint is held by drawn nodes alone. Palette.override_surface() keeps one safe.
func _unheld(body: Node) -> PackedStringArray:
	var worn := {}
	var rows := []
	for view: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		_note(view.material_override, worn)
		_note(view.material_overlay, worn)
		if not view is MeshInstance3D:
			continue
		var kept := {}
		if view.has_meta("surface_overrides"):
			for surface: int in view.get_meta("surface_overrides"):
				kept[surface] = _note(view.get_meta("surface_overrides")[surface], worn)
		for surface: int in view.get_surface_override_material_count():
			var id := _note(view.get_surface_override_material(surface), worn)
			if id != 0 and kept.get(surface) != id:
				rows.append([view.name, surface, id])
	var out := PackedStringArray()
	for row in rows:
		if _holders(row[2]) <= worn[row[2]]:
			out.append("%s surface %d" % [row[0], row[1]])
	return out


# Ids, not paints: a paint kept in a variable here would count as held.
func _note(paint: Material, worn: Dictionary) -> int:
	if paint == null:
		return 0
	var id := paint.get_instance_id()
	worn[id] = worn.get(id, 0) + 1
	return id


# Asking holds it too, and `_asking` is by how much.
func _holders(id: int) -> int:
	return (instance_from_id(id) as Material).get_reference_count() - _asking


func _measure_asking() -> void:
	var view := MeshInstance3D.new()
	view.material_override = StandardMaterial3D.new()
	var id := _note(view.material_override, {})
	_asking = _holders(id) - 1
	t.check("a paint on one node has one holder", _holders(id) == 1 and _asking >= 0, "asking adds %d" % _asking)
	view.free()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


# The renderer looks at changed nodes when it frees a drawn one.
func _settle() -> void:
	RenderingServer.free_rid(RenderingServer.instance_create())


func _spawn(kind: String) -> Node3D:
	var enemy = game.ctx.spawner.spawn_enemy(kind, at)
	if not t.check(kind + " spawned", enemy != null and enemy.kind == kind):
		return null
	return enemy


func _plant(body: Node3D) -> void:
	for view: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if view.mesh != null and view.mesh.get_surface_count() > 0:
			view.set_surface_override_material(0, StandardMaterial3D.new())
			return


func _mark(stage: String, body: Node = null) -> void:
	_settle()
	if paint_log.lines > counted:
		stages.append("%s: %d lines" % [stage, paint_log.lines - counted])
	counted = paint_log.lines
	if body != null:
		if T.plant_active("--plant=wreck" if stage == "wreck" else "--plant=built"):
			_plant(body)
		for part in _unheld(body):
			stages.append("%s: only the node holds %s" % [stage, part])


# How many of its parts were seen through, and how many wrecks it left.
func _life(kind: String) -> Vector2i:
	stages.clear()
	# Built and freed at once. Its dressing is still to come then, so the tree frees it after that.
	var enemy = _spawn(kind)
	if enemy == null:
		return Vector2i.ZERO
	enemy.queue_free()
	await _ticks(1)
	_mark("freed new")
	# Freed whole after it stood.
	enemy = _spawn(kind)
	await _ticks(2)
	_mark("built", enemy)
	enemy.free()
	_mark("freed whole")
	enemy = _spawn(kind)
	await _ticks(2)
	enemy.take_damage(minf(1.0, enemy.hp * 0.1))
	await _ticks(2)
	_mark("hit", enemy if is_instance_valid(enemy) else null)
	var opened := 0
	if is_instance_valid(enemy) and not enemy.is_dead():
		var far := Vector3(0.0, 0.0, 14.0)
		cover.present([enemy], enemy.global_position + far, enemy.global_position - far, BALL_RADIUS)
		for part in enemy.hull_parts():
			opened += int(cover.covers(part))
		await _ticks(2)
		_mark("seen through", enemy)
		# Beaten while the lens still sees through it.
		if not enemy.is_dead():
			enemy.take_damage(1.0e9)
	await _ticks(2)
	# Some pieces are gone in half a second.
	for holder in _wreckage():
		_mark("wreck", holder)
	# A husk that stays behind settles a little later.
	await _ticks(40)
	if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
		enemy.free()
	cover.clear()
	_mark("beaten")
	var wreckage := _wreckage()
	for holder in wreckage:
		_mark("wreck", holder)
	for holder in wreckage:
		holder.free()
	_mark("pieces freed")
	await _ticks(2)
	_mark("after")
	t.check(kind + ": every paint outlives its node", stages.is_empty(), ", ".join(stages))
	return Vector2i(opened, wreckage.size())


func _wreckage() -> Array:
	return root.find_children("LooseParts*", "Node3D", true, false) + root.find_children("DeathScatter*", "Node3D", true, false) \
		+ OffShift.standing(self)
