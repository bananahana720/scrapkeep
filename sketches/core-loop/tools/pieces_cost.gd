extends SceneTree

# What a dozen machines dying in one tick cost, with the crew bodies and with the
# old ones: pieces, triangles, surfaces, and the longest tick beside a quiet one.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
var game
var spawn: Vector3

func _initialize() -> void: _run.call_deferred()

func _frames(s: float) -> void:
	for i in ceili(s * Engine.physics_ticks_per_second): await physics_frame

func _run() -> void:
	EnemyClips.headless = true; EnemyMotion.headless_idle = true
	game = Game.new(); game.test_mode = true; game.table = "park"; root.add_child(game)
	while game.flow == null: await physics_frame
	game.ctx.calm = true; game.player.source = Intent.Scripted.new()
	game.flow.press_start(); game.flow.choose_class(0)
	await _frames(0.1)
	spawn = game.ctx.terrain.spawn_point(1)
	game.player.reset_to(game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	await _frames(1.0)
	for turn in 3:
		for machines in [false, true]:
			for kind in ["chaser", "ramp_flipper", "hooker", "lobber"]: await _dozen(kind, machines, turn)
	quit()

func _dozen(kind: String, machines: bool, turn: int) -> void:
	MachineBody.enabled = machines
	OffShift.clear(self)
	await _frames(3.6)
	var pack := []
	for i in 12: pack.append(game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(spawn.x + 20.0 + (i % 4) * 5.0, spawn.z + (i / 4) * 5.0 - 5.0, 1.5)))
	await _frames(0.5)
	var quiet := 0.0
	for i in 30: quiet += await _tick() / 30.0
	var t0 := Time.get_ticks_usec()
	for enemy in pack: enemy.take_damage(999999.0)
	var blow := Time.get_ticks_usec() - t0
	var ticks := []
	var most := 0; var tris := 0; var surfaces := 0
	for i in 60:
		ticks.append(await _tick())
		var c := _count()
		if c[0] > most: most = c[0]
		if c[1] > tris: tris = c[1]; surfaces = c[2]
	ticks.sort()
	print("C turn %d %s %s: blow %.2f ms, quiet tick %.2f, longest %.2f, third longest %.2f, middle %.2f | pieces %d triangles %d surfaces %d" % [turn, kind, "machine" if machines else "old", blow / 1000.0, quiet, ticks[-1], ticks[-3], ticks[30], most, tris, surfaces])

func _tick() -> float:
	var t0 := Time.get_ticks_usec()
	await physics_frame
	return (Time.get_ticks_usec() - t0) / 1000.0

func _count() -> Array:
	var pieces := 0; var tris := 0; var surfaces := 0
	for name in ["LooseParts*", "DeathScatter*"]:
		for node in game.find_children(name, "Node3D", true, false):
			for view in node.find_children("*", "MeshInstance3D", true, false):
				if view.mesh == null or not view.is_visible_in_tree(): continue
				pieces += 1
				for s in view.mesh.get_surface_count():
					surfaces += 1
					var a: Array = view.mesh.surface_get_arrays(s)
					tris += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	return [pieces, tris, surfaces]
