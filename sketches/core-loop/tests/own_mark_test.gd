extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ActiveFx := preload("res://src/combat/actives/active_fx.gd")
const Reach := preload("res://src/combat/reach.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const T := preload("res://tests/support/t.gd")

# The four own strikes that mark the ground (Silo Battery, Quake Knock, Magnet Sling, Slag Mortar),
# from the press until they are gone: a thin ring and nothing else. No filling, no standing post or
# rail, no filled or raised mesh. And a free aim at a wall lands at its foot.

const FLAT_SHELF := Vector3(-45.0, 15.0, 6.0)
const IDS := ["silo_battery", "quake_knock", "magnet_sling", "slag_mortar"]

var _t := T.new("own_mark_test")
var _game
var _faults := {}


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


# Every mark and mesh of the strike as it stands now.
func _look() -> void:
	for mark in get_nodes_in_group("telegraph"):
		var layers: Array = mark.painter().drawn_layers().keys()
		if not layers.is_empty():
			_faults["standing marks"] = str(layers)
		var light = mark.light()
		if light == null or light.get_instance_shader_parameter("fill").x != 0.0:
			_faults["a filled light"] = "light %s" % light
		elif int(light.get_instance_shader_parameter("fill").y) != GroundLight.DASHED:
			_faults["not the dashed ring"] = "kind %d" % light.get_instance_shader_parameter("fill").y
		elif not (light.get_instance_shader_parameter("tone") as Color).is_equal_approx(ActiveFx.OWN_TONE):
			_faults["not the own tone"] = str(light.get_instance_shader_parameter("tone"))
	for named: String in ["QuakeShockRing*"]:
		for node: MeshInstance3D in _game.combat.find_children(named, "MeshInstance3D", true, false):
			var box := node.mesh.get_aabb()
			var points: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for point in points:
				if Vector2(point.x, point.z).length() < box.size.x * 0.5 - ActiveFx.OWN_RING_M - 0.01 or absf(point.y) > 0.01:
					_faults["a filled or raised mesh"] = "%s at %s" % [node.name, point]


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.tuning.set_option("actives", "on")
	for i in 40:
		await physics_frame
	var rack = _game.combat.get("actives")
	for id: String in IDS:
		_game.player.reset_to(_game.ctx.terrain.drop_point(FLAT_SHELF.x, FLAT_SHELF.z, 2.0))
		rack.rack(id)
		_faults.clear()
		var said: String = rack.press()
		var marks := 0
		for i in Engine.physics_ticks_per_second * 6:
			await physics_frame
			marks = maxi(marks, get_nodes_in_group("telegraph").size())
			_look()
		_t.check("%s marks the ground" % id, said == "" and marks > 0, "said '%s', %d marks" % [said, marks])
		_t.check("%s draws a thin ring and nothing else" % id, _faults.is_empty(), str(_faults))

	# A shelf 12 m up behind a face at x 5.
	var ground := func(p: Vector3) -> float: return clampf((p.x - 5.0) * 3.0, 0.0, 12.0)
	var foot := Reach.foot(Vector3(0.0, 1.0, 0.0), Vector3(12.0, 1.0, 0.0), ground)
	_t.check("an aim on top of a wall lands at its foot", foot.x > 4.0 and ground.call(foot) <= Reach.CLIMB_M, str(foot))
	var bank := func(p: Vector3) -> float: return p.x * 0.5
	_t.check("an aim up a bank that rolls stays where it was",
		Reach.foot(Vector3.ZERO, Vector3(12.0, 0.0, 0.0), bank).is_equal_approx(Vector3(12.0, 0.0, 0.0)))
	var step := func(p: Vector3) -> float: return 1.5 if p.x > 5.0 else 0.0
	_t.check("an aim over a low step stays where it was",
		is_equal_approx(Reach.foot(Vector3.ZERO, Vector3(12.0, 0.0, 0.0), step).x, 12.0))
	quit(_t.verdict())
