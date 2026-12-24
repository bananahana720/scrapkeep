# smoke: fixed-fps=60 (every wait is counted in frames; a busy machine would stretch them)
extends SceneTree
# On a slope the ring of a hand-built ball leans with all it carries until arms and ability parts clear the ground, at any
# side and wherever the arms point. The seat and its levers stay level with the pilot, and on flat ground nothing leans.
# --plant-level leaves the ring level, --plant-seat lets the seat lean too: both turn it red.

const Game := preload("res://src/game.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const CarrierBank := preload("res://src/presentation/carrier_bank.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const TurnRig := preload("res://src/presentation/turn_rig.gd")
const T := preload("res://tests/support/t.gd")

const SLOPES := [0.0, 12.0, 25.0, 45.0, 60.0, 90.0]
const SIDES := 8
const AIMS := [0.0, 0.8, 1.6]
const SLACK := 0.002

var _t := T.new("craft_ball_slopes_test")
var _game
var _hulls := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.tuning.set_option(Tuning.BALL_LOOK_KEY, CraftBall.LOOK)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_wear("runner_gunner")
	await _wait(0.6)
	for pilot: String in CraftBall.KITS:
		_wear(pilot)
		await _wait(1.0)
		for side in 2:
			_game.player.tree.restore_turns(CraftTurns.rows(pilot).map(func(row): return row["pair"][side]["id"]))
			await _wait(CraftBall.SWEEP_S * 2.5)
			_lean("%s, side %d" % [pilot, side + 1])
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()


func _wear(pilot: String) -> void:
	var def: Resource = ClassDef.by_id(pilot)
	_game.run.class_def = def
	_game.player.fit_class(def)
	_game.player.tree.reset(pilot)


func _lean(who: String) -> void:
	var pod: Node3D = _game.presentation.hero_assets.shell_of(_game.player).pod
	var craft: Node3D = pod.get_node_or_null(CraftBall.NODE_NAME)
	var rig: Node3D = pod.get_node_or_null(TurnRig.NODE)
	if not _t.check("%s: ball and parts are on" % who, craft != null and rig != null and not rig.bays().is_empty()):
		return
	var seat: Node3D = craft.find_child("Seat", true, false)
	var said := PackedStringArray()
	for slope: float in SLOPES:
		var deepest := -INF
		var what := ""
		var tilt := 0.0
		var tipped := 0.0
		for side in SIDES:
			var normal := Vector3.UP.rotated(Vector3.RIGHT.rotated(Vector3.UP, TAU * side / SIDES), deg_to_rad(slope))
			for aim: float in AIMS:
				_settle(pod, craft, normal, aim)
				tilt = maxf(tilt, craft.basis.y.angle_to(Vector3.UP))
				tipped = maxf(tipped, seat.global_basis.y.angle_to(pod.global_basis.y))
				var found := _deepest(craft, rig, normal)
				if found[0] > deepest:
					deepest = found[0]
					what = found[1]
		said.append("%d deg: tilt %.0f, deepest %+.2f m (%s)" % [slope, rad_to_deg(tilt), deepest - 1.0, what])
		_t.check("%s: nothing stands in the ground at %d degrees" % [who, slope], deepest <= CarrierBank.LIMIT + SLACK, said[-1])
		_t.check("%s: the seat stays level at %d degrees" % [who, slope], tipped < 0.001, "%.2f deg" % rad_to_deg(tipped))
		if slope == 0.0:
			_t.check("%s: nothing leans on flat ground" % who, tilt < 0.001, "%.2f deg" % rad_to_deg(tilt))
		_t.check("%s: the ring never leans past the slope of %d degrees" % [who, slope], tilt <= deg_to_rad(slope) + 0.001, "%.1f deg" % rad_to_deg(tilt))


func _settle(pod: Node3D, craft: Node3D, normal: Vector3, aim: float) -> void:
	var ring := pod.get_node("WeaponRing") as Node3D
	HeroAssets.update_carrier_bank(pod, Vector3.UP, 100.0)
	ring.basis = Basis(Vector3.UP, aim)
	HeroAssets.update_carrier_bank(pod, normal, 100.0)
	if "--plant-level" in OS.get_cmdline_user_args():
		pod.set_meta("bank_local", Basis.IDENTITY)
	craft.settle()
	if "--plant-seat" in OS.get_cmdline_user_args():
		craft.find_child("Seat", true, false).basis = Basis.IDENTITY


# How far the drawn pieces reach into the slope from the middle of the ball, and which one furthest.
func _deepest(craft: Node3D, rig: Node3D, normal: Vector3) -> Array:
	var best := -INF
	var what := ""
	var middle := craft.global_position
	var views := rig.find_children("*", "MeshInstance3D", true, false)
	views.append_array([craft.find_child("Ring", true, false), craft.find_child("Gun", true, false)])
	for view: MeshInstance3D in views:
		if not _hulls.has(view.mesh):
			_hulls[view.mesh] = view.mesh.create_convex_shape(true, false).points
		var toward := -normal * view.global_basis
		var reach: float = (view.global_position - middle).dot(-normal)
		for point: Vector3 in _hulls[view.mesh]:
			if reach + point.dot(toward) > best:
				best = reach + point.dot(toward)
				what = view.name
	return [best, what]
