extends SceneTree

const Game := preload("res://src/game.gd")
const NearLens := preload("res://src/combat/near_lens.gd")

# The gate crane (combat/rogue_fisher.gd) near the lens, at 60, 90 and 120 Hz: closed, its body goes
# and its feet stay drawn, with its hook line and what hangs on the hook gone with the body. Open, a
# share of it stays on every tick, and its line with it.
# Plants, each a change to the source that turns it red: the feet lose the mark of their own rule;
# _draw_rope() draws the line while the body is gone; shows_while_open() answers false.

var failures := 0
var game
var at := Vector3.ZERO
var view: Camera3D


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	at = game.ctx.terrain.drop_point(0.0, 0.0, 4.8)
	view = Camera3D.new()
	root.add_child(view)
	_cut()
	for hz in [60, 90, 120]:
		_goes_but_for_its_feet(hz)
		_takes_what_hangs(hz)
		_stays_while_open(hz)
		_takes_its_load(hz)
	print("crane_lens_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	view.free()
	game.free()
	quit(0 if failures == 0 else 1)


func _crane(place := {}) -> Node3D:
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", at)
	rogue.set_physics_process(false)
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place(place)
	return rogue


func _ball_at(rogue: Node3D, metres: float) -> void:
	var spot := rogue.global_position + Vector3(metres, 0.0, 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(spot.x, spot.z, 1.05), Vector3.ZERO)


func _part(rogue: Node3D, named: String) -> MeshInstance3D:
	return rogue.find_child(named, true, false) as MeshInstance3D


func _rope(rogue: Node3D) -> Node3D:
	return rogue.find_child("RivalRope", true, false) as Node3D


func _boilers() -> Array:
	var out := []
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node.mesh as ArrayMesh
		# One thrown off is scrap, with a script of its own, and hangs on nothing.
		if node.get_script() == null and not node.is_queued_for_deletion() and mesh != null and mesh.get_surface_count() > 0 and mesh.surface_get_name(0) == "rogue_boiler":
			out.append(node)
	return out


func _triangles(part: MeshInstance3D) -> int:
	return part.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3


# In rig space, where the model's own heights are.
func _feet_box(rogue: Node3D) -> AABB:
	var feet := _part(rogue, "CraneFeet")
	return feet.global_transform * feet.get_aabb()


func _cut() -> void:
	var rogue := _crane()
	_check(_part(rogue, "CraneFeet") == null, "far from the lens its hull is one mesh, and one draw")
	rogue.by_the_lens(1.0)
	var feet := _part(rogue, "CraneFeet")
	var rest := _part(rogue, "GateCraneHull")
	var whole: Node3D = load("res://assets/models/rogues/gate_crane.glb").instantiate()
	var before := _triangles(whole.find_child("GateCraneHull", true, false))
	whole.free()
	_check(feet != null and _triangles(feet) > 0 and _triangles(feet) + _triangles(rest) == before,
		"its hull is cut in two, with no triangle lost (%d and %d of %d)" % [_triangles(feet), _triangles(rest), before])
	var own := feet.get_aabb()
	_check(own.end.y <= float(rogue.FOOT_TOP) + 0.001 and own.size.x > 3.0 and own.size.z > 3.0,
		"the feet are the base it stands on: %.2f wide, %.2f long, up to %.2f" % [own.size.x, own.size.z, own.end.y])
	_check(feet.skin == rest.skin and feet.material_override == rest.material_override, "they are painted and moved as before")
	rogue.by_the_lens(100.0)
	_check(not feet.visible and _triangles(rest) == before, "far off again it is whole")
	rogue.free()


# The lens three metres beside its mast, the ball beyond it.
func _look_from_beside(rogue: Node3D, hz: int) -> NearLens:
	view.global_position = rogue.global_position + Vector3(0.0, 0.0, 3.0)
	view.look_at(rogue.global_position)
	var lens := NearLens.new()
	for i in hz:
		lens.step([rogue], view, rogue.global_position + Vector3(0.0, 0.0, -6.0), 1.0 / hz)
	return lens


func _goes_but_for_its_feet(hz: int) -> void:
	var rogue := _crane()
	rogue.step_sim(1.0 / hz)
	var lens := _look_from_beside(rogue, hz)
	_check(rogue.gone_at_lens and lens.hides(_part(rogue, "GateCraneHull")), "%d Hz: near the lens its body goes" % hz)
	var feet := _part(rogue, "CraneFeet")
	_check(feet != null and feet.visible and not lens.hides(feet), "%d Hz: its feet stay drawn" % hz)
	_check(feet != null and bool(feet.get_meta(NearLens.SOLID, false)), "%d Hz: marked to stay however near they are" % hz)
	var pads := rogue.find_children("*", "MeshInstance3D", true, false).filter(
		func(node): return node.get_meta(NearLens.OWN_RULE, false) and node.name != "CraneFeet")
	_check(pads.size() == 4 and pads.all(func(pad): return not lens.hides(pad)), "%d Hz: so do the four plates on them (%d)" % [hz, pads.size()])
	lens.clear()
	rogue.free()


func _takes_what_hangs(hz: int) -> void:
	# It waits until the ball is past a line well ahead of it.
	var rogue := _crane({"starts_past_z": at.z + 30.0})
	_ball_at(rogue, 20.0)
	rogue.step_sim(1.0 / hz)
	var hung := _boilers()
	_check(rogue.act == rogue.Act.WAIT and hung.size() == 1 and _rope(rogue).visible, "%d Hz: (control) it waits with its boiler on the line" % hz)
	rogue.gone_at_lens = true
	rogue.step_sim(1.0 / hz)
	_check(not _rope(rogue).visible, "%d Hz: gone near the lens, its line goes too" % hz)
	_check(not hung.is_empty() and hung[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
		"%d Hz: and so does the boiler on it, but for its shadow" % hz)
	rogue.gone_at_lens = false
	rogue.step_sim(1.0 / hz)
	_check(_rope(rogue).visible and hung[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "%d Hz: both come back with it" % hz)
	rogue.free()


func _stays_while_open(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 24.0)
	rogue.lay_hook(game.player.ball_position())
	rogue.begin_act(rogue.Act.STUCK)
	rogue.step_sim(1.0 / hz)
	_check(rogue.act == rogue.Act.TOW and rogue.is_weak(), "%d Hz: (control) the ball tows it, and it is open" % hz)
	view.global_position = rogue.global_position + Vector3(0.0, 0.0, 3.0)
	view.look_at(rogue.global_position)
	var lens := NearLens.new()
	var least := 1.0
	var gone := 0
	for i in hz:
		lens.step([rogue], view, rogue.global_position + Vector3(0.0, 0.0, -6.0), 1.0 / hz)
		least = minf(least, lens.kept(rogue).x)
		gone += int(rogue.gone_at_lens or lens.hides(_part(rogue, "GateCraneHull")))
	_check(gone == 0 and least >= NearLens.OPEN_SHARE - 0.001, "%d Hz: open, it is gone on %d ticks and at least %.2f of it stays" % [hz, gone, least])
	_check(lens.kept(rogue).x < 0.5 and lens.thins(rogue) and lens.at_any_distance(rogue), "%d Hz: thinned to that share, whatever the distance" % hz)
	rogue.step_sim(1.0 / hz)
	_check(_rope(rogue).visible, "%d Hz: and its line stays" % hz)
	lens.clear()
	rogue.free()


func _takes_its_load(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 24.0)
	var thrown = game.ctx.spawner.spawn_enemy("chaser", at + Vector3(0.0, 0.0, -14.0))
	thrown.set_physics_process(false)
	thrown.hp = 500.0
	rogue.begin_act(rogue.Act.LIFT)
	rogue.step_sim(1.0 / hz)
	_check(rogue.carries() == thrown and thrown.visible, "%d Hz: (control) it lifts a machine" % hz)
	rogue.gone_at_lens = true
	rogue.step_sim(1.0 / hz)
	_check(not thrown.visible and not _rope(rogue).visible, "%d Hz: gone near the lens, what it lifts goes with it" % hz)
	rogue.free()
	_check(is_instance_valid(thrown) and thrown.visible, "%d Hz: set down, it is drawn again" % hz)
	thrown.free()
