# smoke: solo timeout=180s
extends SceneTree

# guards: src/combat/gap_net.gd _shock_below _string
# PLANT --plant-no-shock -> [standing on the mark: shocks], [rolling over it at 6 m/s: shocks]
# PLANT --plant-pushes -> [standing on the mark: no push]
#
# In the parks a net machine stands on level ground, with no gap to hang its net over. The red mark under the live net has
# to mean something there: it shocks a slow ball that is on it, once, without taking its speed. A fast one goes through.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const GapNet := preload("res://src/combat/gap_net.gd")
const T := preload("res://tests/support/t.gd")
const PlantLines := preload("res://tests/support/plant_lines.gd")

# The longest a charge may take, from the machine's arrival to its end.
const CHARGE_S := 6.7
const ISLANDS_STAGE := 5

var t := T.new("gap_net_ground_test")
var game: Game
var home := Vector3.ZERO


func _initialize() -> void:
	PlantLines.lay({
		"--plant-no-shock": ["res://src/combat/gap_net.gd", "	_shock_below(player, ball)\n", ""],
		"--plant-pushes": ["res://src/combat/gap_net.gd", "hit_player.emit(SHOCK_DAMAGE, Vector3.ZERO)", "hit_player.emit(SHOCK_DAMAGE, Vector3.UP)"],
	})
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	@warning_ignore("unsafe_method_access")
	game.flow.press_start()
	@warning_ignore("unsafe_method_access")
	game.flow.choose_class(0)
	@warning_ignore("unsafe_method_access")
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float) -> void: pass
	await physics_frame
	# The big level deck in the Islands, one of the two parks where it stands. No gap is near.
	game.flow.force_warden = false
	@warning_ignore("unsafe_method_access")
	game.flow.enter_stage(ISLANDS_STAGE, Vector3.ZERO, false)
	for tick in 60:
		await physics_frame
	home = Vector3(5.0, 0.0, 515.0)
	await _pass("standing on the mark", 0.0, 0.0, [GapNet.SHOCK_DAMAGE])
	await _pass("standing beside the mark", 0.0, 3.0, [])
	await _pass("rolling over it at 6 m/s", 6.0, 0.0, [GapNet.SHOCK_DAMAGE])
	await _pass("cruising over it at 20 m/s", 20.0, 0.0, [])
	game.free()
	quit(t.verdict())


# One charge with the ball `aside` metres off the middle of the mark, along the way the net faces, or rolling over it.
func _pass(who: String, speed: float, aside: float, want: Array) -> void:
	for enemy: Node in get_nodes_in_group("enemy"):
		enemy.free()
	var terrain: RefCounted = game.ctx.terrain
	@warning_ignore("unsafe_method_access")
	game.player.reset_to(terrain.drop_point(home.x, home.z, 1.02))
	await physics_frame
	@warning_ignore("unsafe_method_access")
	var net: Node3D = game.combat.spawn_enemy("gap_net", terrain.drop_point(home.x + 12.0, home.z, 1.5))
	var facts := []
	var hits := []
	@warning_ignore("unsafe_method_access", "unsafe_property_access")
	net.attack_phase.connect(func(fact: Dictionary) -> void: facts.append([fact.phase, Engine.get_physics_frames()]))
	@warning_ignore("unsafe_method_access", "unsafe_property_access")
	net.hit_player.connect(func(amount: float, shove: Vector3) -> void: hits.append([amount, shove, Engine.get_physics_frames()]))
	await physics_frame
	await physics_frame
	@warning_ignore("return_value_discarded", "unsafe_property_access")
	t.eq("%s: no gap here, so the net stands on the ground" % who, net.gap_length, 0.0)
	@warning_ignore("unsafe_property_access")
	var row: Dictionary = net.nets[0]
	var way: Vector3 = row["normal"]
	@warning_ignore("return_value_discarded")
	t.check("%s: the net hangs between its post and the ball" % who, way.dot(Vector3.LEFT) > 0.95, str(way))
	var spot: Vector3 = row["center"] + way * aside
	var before := 0.0
	var after := 0.0
	for tick in int(CHARGE_S * Engine.physics_ticks_per_second):
		if facts.is_empty() or facts[-1][0] == "windup":
			if speed <= 0.0:
				game.player.source.hold = {"brake_held": true}
				if tick % 30 == 0:
					@warning_ignore("unsafe_method_access")
					game.player.reset_to(terrain.drop_point(spot.x, spot.z, 1.02))
		elif facts[-1][0] == "strike":
			var since: int = Engine.get_physics_frames() - int(facts[-1][1])
			if speed > 0.0 and since == 1:
				game.player.source.hold = {}
				# Slantwise, so that it does not run into the post.
				var over := (way.cross(Vector3.UP) * 2.0 - way).normalized()
				var from := spot - over * 3.0
				@warning_ignore("unsafe_method_access")
				game.player.reset_to(terrain.drop_point(from.x, from.z, 1.02), over * speed)
			if speed > 0.0 and since > 5:
				@warning_ignore("unsafe_method_access")
				var pace: float = game.player.planar_velocity().length()
				if hits.is_empty():
					before = pace
				elif after <= 0.0:
					after = pace
		else:
			break
		await physics_frame
	# A ball that cruises over it may be a hair off the ground, and then it tears the net or knocks the post down.
	var phases := facts.map(func(f: Array) -> Variant: return f[0])
	@warning_ignore("return_value_discarded")
	t.check("%s: the net was charged" % who, phases == ["windup", "strike", "recover"] or (speed >= 20.0 and phases == ["windup", "strike", "cancelled"]), str(facts))
	var told := (int(facts[1][1]) - int(facts[0][1])) / float(Engine.physics_ticks_per_second) if facts.size() > 1 else 0.0
	@warning_ignore("return_value_discarded")
	t.check("%s: after the whole warning" % who, told >= GapNet.PRIMARY_WARN - 0.001, "%.3f s" % told)
	@warning_ignore("return_value_discarded")
	t.eq("%s: shocks" % who, hits.map(func(h: Array) -> Variant: return h[0]), want)
	@warning_ignore("return_value_discarded")
	t.check("%s: no push" % who, hits.all(func(h: Array) -> bool: return h[1] == Vector3.ZERO), str(hits))
	if speed > 0.0 and not want.is_empty():
		@warning_ignore("return_value_discarded")
		t.check("%s: it keeps its speed" % who, after >= before * 0.95 and before > 0.0, "%.2f then %.2f m/s" % [before, after])
	game.player.source.hold = {}
	if is_instance_valid(net):
		net.queue_free()
	await physics_frame
