# 2026-10-12, W13 smoke triage: class c re-pin for ea699dc.
# freed pilot clip big_cheer -> unlock in the PE-0 rescue action; cage geometry and timing pins stay.
extends SceneTree

const Game := preload("res://src/game.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const Surface := preload("res://src/presentation/character_surface.gd")
const Site := preload("res://src/world/rescue_site.gd")
const Palette := preload("res://src/core/palette.gd")
const Interactables := preload("res://src/world/interactables.gd")
var failures := 0
var game
var rescued := []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		print("cage assertion: " + reason)


func _coloured(node: Node) -> int:
	var count := 0
	for view: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or not view.mesh is ArrayMesh:
			continue
		for s in view.mesh.get_surface_count():
			var mat := view.get_active_material(s) as BaseMaterial3D
			var arrays := view.mesh.surface_get_arrays(s)
			if mat != null and mat.vertex_color_use_as_albedo and arrays[Mesh.ARRAY_COLOR] != null:
				count += 1
	return count


# Every drawn part of a hand-built pilot carries one of the painted surfaces. What only casts the shadow is plain.
func _painted(pilot: Node3D) -> bool:
	var drawn := 0
	for view: MeshInstance3D in pilot.find_children("*", "MeshInstance3D", true, false):
		if not view.visible or view.mesh == null or view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		for s in view.mesh.get_surface_count():
			var mat := view.get_active_material(s) as ShaderMaterial
			if mat == null or mat.shader not in Surface.SHADERS:
				print("unpainted: %s %d %s" % [view.name, s, view.get_active_material(s)])
				return false
			drawn += 1
	return drawn > 0


func _cage_check(cage, pilot_id: String) -> void:
	_check(cage != null, "real stage builds rescue cage")
	if cage == null:
		return
	var frame := cage.find_child("CageFrame", true, false) as MeshInstance3D
	_check(frame != null and frame.mesh is ArrayMesh, "cage GLB is drawn; greybox fallback is not accepted")
	if frame == null:
		var boxes := 0
		for view: MeshInstance3D in cage.find_children("*", "MeshInstance3D", true, false):
			if view.mesh is BoxMesh and view.get_parent() == cage._bars:
				boxes += 1
		print("cage fallback: old greybox bars=%d" % boxes)
		return
	_check(_coloured(cage) >= 4, "cage consumes vertex colours")
	for part_name in Site.REQUIRED:
		var view := cage.find_child(part_name, true, false) as MeshInstance3D
		_check(view != null and view.mesh != null, "cage part " + part_name)
		if view != null and view.mesh != null:
			var mat := view.get_active_material(0) as BaseMaterial3D
			var arrays := view.mesh.surface_get_arrays(0)
			_check(mat != null and mat.vertex_color_use_as_albedo
				and arrays[Mesh.ARRAY_COLOR] != null
				and arrays[Mesh.ARRAY_COLOR].size() == arrays[Mesh.ARRAY_VERTEX].size(),
				part_name + " draws its exported vertex colours")
	# The bars are solid since a hit opens the cage: one body, their box, and nothing else.
	var bodies: Array = cage.find_children("*", "CollisionObject3D", true, false)
	_check(bodies.size() == 1 and bodies[0] is StaticBody3D and bodies[0].name == &"CageBars", "the cage's only physics body is its bars")
	var pilot := cage.find_child("AnimatedPilot", true, false) as Node3D
	_check(pilot != null and pilot.scene_file_path == CraftBall.model_of(pilot_id), "correct existing pilot is seated")
	if pilot != null:
		_check(_painted(pilot), "every part of the pilot is drawn with its painted art")
		_check(is_equal_approx(cage._pilot.rotation.y, PI), "pilot faces the gate opening")
	_check(cage.family == "ally" and cage._signal.emission.is_equal_approx(Interactables.color("ally")), "ally role is retained")
	_check(not cage.spent and not cage.breaking and cage._bars.visible, "locked gate is visible")
	_check(cage.ready_now() and is_equal_approx(cage.gauge(), -1.0) and cage.terms() != "", "locked cage ready with -1 gauge and prompt terms")
	_check(cage._animator != null and cage._animator.assigned_animation == "slump", "locked pilot is slumped")
	cage.fire()
	_check(not cage.ready_now() and is_equal_approx(cage.gauge(), 0.0), "breaking cage leaves ready_now and starts gauge at 0")
	_check(cage.breaking and not cage._bars.visible and cage._open_walls.visible, "the door flies on the hit itself")
	cage.tick(Site.BREAK_SECONDS * 0.5)
	_check(is_equal_approx(cage.gauge(), 0.5), "halfway break gauge reaches 0.5")
	_check(not cage.spent and cage._pilot != null, "the pilot is still getting up")
	_check(cage._animator != null and cage._animator.assigned_animation == "heave", "freeing pilot braces against the lock")
	cage.tick(Site.BREAK_SECONDS * 0.5)
	var freed_gate := cage.find_child("CageGate", true, false) as MeshInstance3D
	_check(cage.spent and not cage._bars.visible and freed_gate != null
		and absf(cage._freed_wall.rotation.x) > deg_to_rad(60.0), "freed folds the exit wall")
	var out = game.presentation.neighbours.freed()
	_check(cage._pilot == null and out != null and out.find_child("AnimatedPilot", true, false) == pilot,
		"the same pilot is out of the cage, with the neighbours")
	_check(rescued.count(cage.quest) == 1, "rescue event emitted once")
	_check(game.world.rescue.is_done(cage.quest), "completed rescue recorded on site: " + cage.quest)
	cage.fire()
	cage.tick(10)
	_check(rescued.count(cage.quest) == 1, "freed rescue cannot emit twice")


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	for tick in 600:
		if game.flow != null:
			break
		await physics_frame
	_check(game.flow != null, "game initialized")
	if game.flow == null:
		_finish()
		return
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.ctx.calm = true
	game.events.rescue_completed.connect(func(quest: String): rescued.append(quest))
	game.flow.press_start()
	game.flow.choose_class(0)
	for row in [[1, "rivet", "runner_gunner"], [3, "dig", "demolitions_caster"]]:
		game.world.rescue._done.clear()
		game.flow.enter_stage(row[0], Vector3.ZERO, false)
		await process_frame
		_cage_check(game.world.rescue.cage(row[1]), row[2])
	var parts: Array = Site.parts()
	var tris := 0
	var verts := 0
	for part in parts:
		var arrays: Array = part.mesh.surface_get_arrays(0)
		verts += arrays[Mesh.ARRAY_VERTEX].size()
		tris += arrays[Mesh.ARRAY_INDEX].size() / 3
	print("rescue cage budget: %d T / %d V / %d D" % [tris, verts, parts.size()])
	_check(tris > 0 and tris <= 1100 and verts <= 2100 and parts.size() == 4, "cage asset budget")
	_check(Site.BREAK_SECONDS == 0.25 and Site.RING_RADIUS == 4.0, "the cage opens while the ball is still there")
	_finish()


func _finish() -> void:
	if game != null:
		game.free()
	print("rescue_cage_asset_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
