extends SceneTree
# smoke: fixed-fps=60 timeout=180s
# In a shallow hollow, along it and across it, every crew machine stands as deep as on its round middle alone: a long
# hull box that reaches down to the ground would rest on its two ends there and hold the wheels up.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const T := preload("res://tests/support/t.gd")

const SIDE_DEG := 6.0
const LIFTED_M := 0.02
const WAYS := {"across": 0.0, "along": PI * 0.5}
# It goes to its own place on the island, whatever it is spawned on.
const PICKS_ITS_PLACE := ["dispatcher"]
const GAP_M := 6.0

var t := T.new("machine_hollow_test")
var game


func _initialize() -> void:
	EnemyClips.headless = true
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 3:
		await physics_frame
	var bottom: Vector3 = game.player.ball_position() + Vector3(0.0, 90.0, 0.0)
	for side: float in [-1.0, 1.0]:
		_slab(bottom, side)
	game.player.reset_to(bottom + Vector3(0.0, 6.0, 20.0))
	await physics_frame
	game.player.body().freeze = true
	for way: String in WAYS:
		var bare := await _stand(bottom, WAYS[way], false)
		var whole := await _stand(bottom, WAYS[way], true)
		for kind: String in whole:
			var by: float = whole[kind] - bare[kind]
			t.check("%s is not held up by its hull boxes in a hollow, %s it" % [kind, way], is_finite(by) and by <= LIFTED_M, "%.3f m" % by)
	game.free()
	quit(t.verdict())


# One of the two sides that meet in the bottom, which runs along x.
func _slab(bottom: Vector3, side: float) -> void:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120.0, 1.0, 20.0)
	shape.shape = box
	slab.add_child(shape)
	root.add_child(slab)
	var lean := Basis(Vector3.RIGHT, -side * deg_to_rad(SIDE_DEG))
	slab.global_transform = Transform3D(lean, bottom + lean * Vector3(0.0, -0.5, side * 10.0))


# How high over the bottom each one comes to rest, INF if it is not on the ground.
func _stand(bottom: Vector3, turned: float, boxes: bool) -> Dictionary:
	var kinds := MachineBody.BUILT.filter(func(kind: String) -> bool: return not kind in PICKS_ITS_PLACE)
	var units := {}
	for kind: String in kinds:
		var unit = game.combat.spawn_enemy(kind, bottom + Vector3((units.size() - kinds.size() * 0.5) * GAP_M, 2.0, 0.0))
		if "walk_speed" in unit:
			unit.walk_speed = 0.0
		unit.target = null
		unit.rotation.y = turned
		units[kind] = unit
	for i in 150:
		for kind: String in units:
			var unit = units[kind]
			for part in unit.get_shape_owners() if not boxes else []:
				if unit.shape_owner_get_owner(part) == unit:
					unit.shape_owner_set_disabled(part, true)
		await physics_frame
	var over := {}
	for kind: String in units:
		var unit = units[kind]
		over[kind] = unit.global_position.y - unit.half_height - bottom.y if unit.is_on_floor() else INF
		unit.free()
	return over
