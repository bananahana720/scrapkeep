extends SceneTree

# Every kind whose body is a crew machine breaks into the pieces of its own
# file, and one whose file is missing breaks like the old bodies.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const ShellBurst := preload("res://src/presentation/shell_burst.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")

var game
var at: Vector3
var t := T.new("machine_pieces_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _run() -> void:
	# Headless seats no moving rig by itself.
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await _frames(0.1)
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	game.player.reset_to(game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	await _frames(0.5)
	at = game.ctx.terrain.drop_point(spawn.x + 24.0, spawn.z, 1.5)
	var kinds := MachineBody.BUILT.filter(func(kind: String) -> bool: return MachineBody.parts_scene(kind) != null and not WindupRows.ROWS.get(kind, {}).get("death", {}).is_empty())
	t.check("there are crew machines", kinds.size() >= 2, str(kinds))
	# The park breaks one of each behind the curtain when it opens.
	await _frames(EnemyMotion.TOGETHER_S)
	for kind in kinds:
		await _breaks(kind)
	await _few_on_low(kinds[0])
	await _several_together(kinds[0])
	await _missing_file(kinds[0])
	quit(t.verdict())


# The meshes of a kind's own file, biggest first.
func _in_file(kind: String) -> Array:
	var scene: Node = MachineBody.parts_scene(kind).instantiate()
	var meshes: Array = scene.find_children("*", "MeshInstance3D", true, false).map(func(view) -> Mesh: return view.mesh)
	meshes.sort_custom(func(a: Mesh, b: Mesh) -> bool: return a.get_aabb().get_volume() > b.get_aabb().get_volume())
	scene.free()
	return meshes


# Only what broke here: somewhere else in the park a machine may fall by itself.
func _holders(holder: String) -> Array:
	return game.find_children(holder + "*", "Node3D", true, false).filter(func(node: Node3D) -> bool: return node.global_position.distance_to(at) < 40.0)


func _flying(holder: String) -> Array:
	var meshes := []
	for node in _holders(holder):
		for view in node.find_children("*", "MeshInstance3D", true, false):
			if view.mesh != null and not view is ShellBurst:
				meshes.append(view.mesh)
	return meshes


func _all_gone() -> void:
	OffShift.clear(self)
	for i in 60:
		if EnemyMotion.live_parts() == 0:
			return
		await _frames(0.1)


func _breaks(kind: String) -> void:
	await _all_gone()
	var file := _in_file(kind)
	var enemy = game.combat.spawn_enemy(kind, at)
	await _frames(0.2)
	t.check("%s stands as a crew machine" % kind, enemy.machine != null)
	var wheels: bool = enemy.machine != null and enemy.machine.parts().any(func(row: Dictionary) -> bool: return row.rolls)
	EnemyMotion.scatter(enemy, kind, Vector3.RIGHT, Callable(game.ctx.terrain, "height"))
	var out := _flying("LooseParts")
	t.check("%s breaks into its own pieces" % kind, out.size() >= 3 and out.size() <= EnemyMotion.MACHINE_PIECES and out.all(func(mesh: Mesh) -> bool: return mesh in file), "%d pieces" % out.size())
	var want_top: Array = file.slice(0, 2 if wheels and out.size() == EnemyMotion.LOW_MACHINE_PIECES else 3)
	var runs := false
	if wheels:
		for node in _holders("LooseParts"):
			runs = runs or node.get_children().any(func(piece: Node) -> bool: return piece.has_meta("rim"))
	var top_ok: bool = want_top.all(func(mesh: Mesh) -> bool: return mesh in out) and (not wheels or out.size() != EnemyMotion.LOW_MACHINE_PIECES or runs)
	t.check("%s: two biggest and a wheel (or three biggest)" % kind, top_ok,
		"%d pieces, wheels=%s, wheel_runs=%s" % [out.size(), wheels, runs])
	t.check("%s: nothing of the old kit" % kind, _flying("DeathScatter").is_empty())
	if wheels:
		t.check("%s: a wheel runs on" % kind, runs)
	enemy.queue_free()
	await _all_gone()
	# The whole way, as the ball does it.
	enemy = game.combat.spawn_enemy(kind, at)
	await _frames(0.2)
	enemy.take_damage(999999.0)
	var seen := {}
	for i in ceili(0.5 * Engine.physics_ticks_per_second):
		await physics_frame
		for mesh in _flying("LooseParts"):
			seen[mesh] = true
		for mesh in _flying("DeathScatter"):
			seen["old"] = true
	var stays := OffShift.manner_of(kind) != ""
	t.check("%s beaten: only its own parts fly" % kind, not seen.has("old") and seen.size() >= (1 if stays else 3) and seen.keys().all(func(mesh) -> bool: return mesh in file), str(seen.size()))
	t.eq("%s beaten: stays or not" % kind, OffShift.standing(self).size(), 1 if stays else 0)
	# Let the clip's split and the close-together wreck cap clear before the next kind.
	var split := EnemyMotion.split_time(kind)
	await _frames((split if is_finite(split) else 0.0) + EnemyMotion.TOGETHER_S)


func _few_on_low(kind: String) -> void:
	await _all_gone()
	var usual := GraphicsPreset.current
	GraphicsPreset.current = "low"
	var enemy = game.combat.spawn_enemy(kind, at)
	await _frames(0.2)
	EnemyMotion.scatter(enemy, kind, Vector3.RIGHT)
	var out := _flying("LooseParts")
	var file := _in_file(kind)
	t.check("the low setting shows only the three biggest", out.size() == 3 and file.slice(0, 3).all(func(mesh: Mesh) -> bool: return mesh in out), str(out.size()))
	GraphicsPreset.current = usual
	enemy.queue_free()


func _several_together(kind: String) -> void:
	await _all_gone()
	await _frames(EnemyMotion.TOGETHER_S)
	var counts := []
	for i in 12:
		var enemy = game.combat.spawn_enemy(kind, at + Vector3.RIGHT * i * 3.0)
		var before := EnemyMotion.live_parts()
		EnemyMotion.scatter(enemy, kind, Vector3.RIGHT)
		counts.append(EnemyMotion.live_parts() - before)
		enemy.queue_free()
	t.check("of a dozen at once the first stays rich", counts[0] >= 4, str(counts))
	t.check("and all together keep to their number", counts.slice(1).max() <= 3 and EnemyMotion.live_parts() <= EnemyMotion.LIVE_PARTS, str(counts))
	await _all_gone()
	await _frames(EnemyMotion.TOGETHER_S)
	var alone = game.combat.spawn_enemy(kind, at)
	EnemyMotion.scatter(alone, kind, Vector3.RIGHT)
	t.check("a single one later is rich again", EnemyMotion.live_parts() == counts[0], str(EnemyMotion.live_parts()))
	alone.queue_free()


# The body stands without a list of pieces, as it does when the file is missing.
func _missing_file(kind: String) -> void:
	await _all_gone()
	t.check("nobody asks for a file that is not there", MachineBody.parts_scene("no_such_machine") == null)
	var row: Dictionary = MachineBody.stock(kind)
	var pieces: Dictionary = row.pieces
	row.pieces = {}
	var enemy = game.combat.spawn_enemy(kind, at)
	await _frames(0.2)
	EnemyMotion.scatter(enemy, kind, Vector3.RIGHT)
	t.check("without its file it breaks like the old bodies", _flying("LooseParts").is_empty() and _flying("DeathScatter").size() >= 3)
	enemy.queue_free()
	row.pieces = pieces
	await _all_gone()
