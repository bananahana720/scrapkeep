extends SceneTree

const Game := preload("res://src/game.gd")
const Site := preload("res://src/world/rescue_site.gd")
const Palette := preload("res://src/core/palette.gd")
const Interactables := preload("res://src/world/interactables.gd")
const T := preload("res://tests/support/t.gd")
var _t := T.new("rescue_cage_asset_test")
var game
var rescued := []


func _initialize() -> void:
	_run.call_deferred()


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


func _cage_check(cage, pilot_file: String) -> void:
	_t.check("real stage builds rescue cage", cage != null)
	if cage == null:
		return
	var frame := cage.find_child("CageFrame", true, false) as MeshInstance3D
	_t.check("cage GLB is drawn; greybox fallback is not accepted", frame != null and frame.mesh is ArrayMesh)
	if frame == null:
		var boxes := 0
		for view: MeshInstance3D in cage.find_children("*", "MeshInstance3D", true, false):
			if view.mesh is BoxMesh and view.get_parent() == cage._bars:
				boxes += 1
		print("cage fallback: old greybox bars=%d" % boxes)
		return
	_t.check("cage consumes vertex colours", _coloured(cage) >= 4)
	for part_name in Site.REQUIRED:
		var view := cage.find_child(part_name, true, false) as MeshInstance3D
		_t.check("cage part " + part_name, view != null and view.mesh != null)
		if view != null and view.mesh != null:
			var mat := view.get_active_material(0) as BaseMaterial3D
			var arrays := view.mesh.surface_get_arrays(0)
			_t.check(part_name + " draws its exported vertex colours",
				mat != null and mat.vertex_color_use_as_albedo
				and arrays[Mesh.ARRAY_COLOR] != null
				and arrays[Mesh.ARRAY_COLOR].size() == arrays[Mesh.ARRAY_VERTEX].size())
	_t.check("rescue has no new physics bodies", cage.find_children("*", "CollisionObject3D", true, false).is_empty())
	var pilot := cage.find_child("AnimatedPilot", true, false) as Node3D
	_t.check("correct existing pilot is seated", pilot != null and pilot.scene_file_path.ends_with(pilot_file))
	if pilot != null:
		_t.check("pilot consumes vertex-colour materials", _coloured(pilot) > 0)
		_t.check("pilot faces the gate opening", is_equal_approx(cage._pilot.rotation.y, PI))
	_t.check("ally role is retained", cage.family == "ally" and cage._signal.emission.is_equal_approx(Interactables.color("ally")))
	var latch := cage._latch.transform as Transform3D
	var locked_energy: float = cage._signal.emission_energy_multiplier
	_t.check("locked gate is visible", not cage.spent and not cage.breaking and cage._bars.visible)
	_t.check("locked pilot is slumped", cage._animator != null and cage._animator.assigned_animation == "slump")
	cage.fire()
	_t.check("freeing immediately changes latch light", cage.breaking and cage._signal.emission_energy_multiplier != locked_energy)
	cage.tick(Site.BREAK_SECONDS * 0.5)
	_t.check("freeing moves latch before completion", not cage._latch.transform.is_equal_approx(latch) and cage._bars.visible and not cage.spent)
	_t.check("freeing pilot braces against the lock", cage._animator != null and cage._animator.assigned_animation == "heave")
	cage.tick(Site.BREAK_SECONDS * 0.5)
	var freed_gate := cage.find_child("CageGate", true, false) as MeshInstance3D
	_t.check("freed folds the exit wall and pilot cheers",
		cage.spent and not cage._bars.visible and freed_gate != null
		and absf(cage._freed_wall.rotation.x) > deg_to_rad(60.0)
		and cage._animator != null and cage._animator.assigned_animation == "unlock")
	_t.check("rescue event emitted once", rescued.count(cage.quest) == 1)
	cage.fire()
	cage.tick(10)
	_t.check("freed rescue cannot emit twice", rescued.count(cage.quest) == 1)


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	for tick in 600:
		if game.flow != null:
			break
		await physics_frame
	_t.check("game initialized", game.flow != null)
	if game.flow == null:
		_finish()
		return
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.ctx.calm = true
	game.events.rescue_completed.connect(func(quest: String): rescued.append(quest))
	game.flow.press_start()
	game.flow.choose_class(0)
	for row in [[1, "rivet", "pilot_rivet_anim.glb"], [3, "dig", "pilot_kest_anim.glb"]]:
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
	_t.check("cage asset budget", tris > 0 and tris <= 1100 and verts <= 2100 and parts.size() == 4)
	_t.check("rescue constants unchanged", Site.BREAK_SECONDS == 2.0 and Site.RING_RADIUS == 4.0)
	var source := FileAccess.get_file_as_string("res://src/world/rescue_site.gd")
	for method in GAMEPLAY_PINS:
		var body := source.get_slice("\tfunc " + method, 1).get_slice("\n\n", 0)
		body = body.replace("\n\t\t_visual_state()", "").strip_edges()
		_t.check("unchanged rescue logic: " + method, body.sha256_text() == GAMEPLAY_PINS[method])
	_finish()


const GAMEPLAY_PINS := {
	"ready_now()": "0060043e7f67817e46894fe11cf978a3303acd50dceacf9b14670d76a6ef120c",
	"gauge()": "e06ffece5391077a014123fa855cf6ffc78a569453eb8c59fb73dc2f400a32cb",
	"terms()": "64019d70ab6e4a0d41b327aaabc14544c7e1ffa36f4b937fc4cb8ad6b9d669af",
	"fire()": "d8de13993e8a10a3e061db6f46b2107a70a7b42e95a382cd57c9387cc07ad150",
	"tick(delta: float)": "aef639e09a4397398ba5a3c0d1293ab5181c56c57360d9d4b812f578f3fef295",
}


func _finish() -> void:
	if game != null:
		game.free()
	quit(_t.verdict())
