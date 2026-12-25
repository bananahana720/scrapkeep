extends SceneTree
# smoke: solo timeout=1500s fixed-fps=90
# Whatever way the ball comes into the next place, its player looks as far aside from the ball's direction as before, and
# the key they hold pushes the same way on the screen. The table: every change of place in a run, looked at from every
# angle of ASIDE, and once more with the player turning the view in the flight. A retry and a continued run look along
# the way in. Run one change alone with --change=NAME; --change=near takes the first three.
# PLANT --plant-straight sets the view onto the ball's direction right after each change -> [... turns with the ball]
# PLANT --plant-stiff takes back what the player turns in the flight -> [... keeps what the player turned]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RunStore := preload("res://src/core/run_store.gd")
const T := preload("res://tests/support/t.gd")
const DIR := "user://arrival_view_test/"
const PATH := DIR + "run.json"
# from: the park it starts in. by: over its water, in the flight behind its arch, after its boss, or the last ride.
const CHANGES := {
	"dam_flume": {"from": 1, "by": "water"},
	"flume_boss": {"from": 2, "by": "water"},
	"boss_pit": {"from": 2, "by": "win"},
	"pit_sinkhole": {"from": 3, "by": "flight"},
	"sinkhole_boss": {"from": 4, "by": "flight"},
	"boss_islands": {"from": 4, "by": "win"},
	"islands_crown": {"from": 5, "by": "flight"},
	"crown_boss": {"from": 6, "by": "flight"},
	"boss_lap": {"from": 6, "by": "lap"},
}
const NEAR := ["dam_flume", "flume_boss", "boss_pit"]
const ASIDE := [0.0, 45.0, -45.0, 90.0, -90.0, 180.0]
const TURNED := 60.0
const TURN_TICKS := 40
const KEPT_DEG := 5.0
const SLOWS_MPS := 0.1
const HZ := 90
const RIDE_S := 45

var _t := T.new("arrival_view_test")
var _game
var _offers: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if _t.refused:
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	var names: Array = CHANGES.keys()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--change="):
			var one := arg.trim_prefix("--change=")
			names = NEAR if one == "near" else [one]
	for name: String in names:
		if _t.check(name + " has a row", CHANGES.has(name)):
			await _change(name, CHANGES[name])
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
	quit(_t.verdict())


func _change(name: String, row: Dictionary) -> void:
	_boot()
	for aside: float in ASIDE:
		if _game.run.over:
			_game.free()
			_boot()
		await _cross("%s, %.0f aside" % [name, aside], row, aside, 0.0)
	if row.by == "flight":
		await _cross(name + ", turned in the flight", row, 0.0, TURNED)
	if row.by != "lap":
		_game.camera.yaw += PI * 0.5
		await _ticks(HZ / 2)
		_game.flow.retry_stage()
		_looks_ahead(name + " looks ahead after a retry")
		await _continues(name)
	_game.free()


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = PATH
	root.add_child(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.events.reward_offered.connect(func(shown: Array) -> void: _offers = shown.duplicate())


func _cross(label: String, row: Dictionary, aside: float, turned: float) -> void:
	var flow = _game.flow
	var before := {}
	if row.by in ["win", "lap"]:
		before = await _wins(label, row, aside)
	else:
		before = await _rides_out(label, row, aside, turned)
	if before.is_empty():
		return
	if T.plant_active("--plant-straight"):
		_game.camera.snap(_flat(_game.player.state.velocity))
	var after := _sees()
	var off := _deg(before.view - before.travel, after.view - after.travel) - turned
	if turned != 0.0:
		_t.check(label + " keeps what the player turned", absf(off) <= KEPT_DEG, "%.0f turned, %.1f off" % [turned, off])
		return
	_t.check(label + " turns with the ball", absf(off) <= KEPT_DEG, "travel turned %.1f, view turned %.1f, %.1f off, in %s" % [
		_deg(before.travel, after.travel), _deg(before.view, after.view), off, flow.state_name()])
	_t.check(label + " keeps its speed", after.speed >= before.speed - SLOWS_MPS, "%.2f to %.2f m/s" % [before.speed, after.speed])
	await _ticks(2)
	var held := _sees()
	_t.check(label + " pushes the same way", absf(_deg(before.push - before.view, held.push - held.view)) <= KEPT_DEG
		and absf(_deg(before.push - before.travel, held.push - held.travel)) <= KEPT_DEG,
		"from the view %.1f to %.1f, from the travel %.1f to %.1f" % [_deg(before.view, before.push), _deg(held.view, held.push), _deg(before.travel, before.push), _deg(held.travel, held.push)])
	if label.begins_with("flume_boss") and aside == 0.0:
		await _finds_the_boss(label)


# Through an arch and on until the next place: what was seen last before the ball got its new direction.
func _rides_out(label: String, row: Dictionary, aside: float, turned: float) -> Dictionary:
	var flow = _game.flow
	var player = _game.player
	_offers = []
	player.source.hold = {}
	flow.enter_stage(row.from, Vector3.ZERO, false)
	await _ticks(3)
	flow.unseal()
	for i in 20 * HZ:
		if not _offers.is_empty():
			break
		await physics_frame
	if not _t.check(label + " sees the arches", not _offers.is_empty(), flow.state_name()):
		return {}
	var arch: Dictionary = _offers[_offers.size() >> 1]
	var from: Vector3 = arch.at - arch.facing * 14.0
	player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, player.tuning.RADIUS + 0.05), arch.facing * 21.0)
	_game.camera.snap(arch.facing)
	_look(aside)
	var before := {}
	for i in 5 * HZ:
		if flow.state != flow.GATES:
			break
		before = _sees()
		await physics_frame
	if not _t.check(label + " has its card", flow.state == flow.LAUNCH, flow.state_name()):
		return {}
	var gone := 0
	for i in RIDE_S * HZ:
		if flow.state != flow.LAUNCH:
			break
		# The flight turns the ball on the way, the water only at its end.
		if row.by == "water":
			before = _sees()
		if gone < TURN_TICKS and turned != 0.0:
			gone += 1
			if not T.plant_active("--plant-stiff"):
				_game.camera.yaw += deg_to_rad(turned) / TURN_TICKS
		await physics_frame
	return before if _t.check(label + " arrives", flow.state in [flow.STAGE, flow.BEACON, flow.BOSS], flow.state_name()) else {}


# The boss falls while the ball rolls: what was seen last before the next place.
func _wins(label: String, row: Dictionary, aside: float) -> Dictionary:
	var flow = _game.flow
	flow.enter_stage(row.from, Vector3.ZERO, false)
	await _ticks(3)
	flow.enter_boss(Vector3.FORWARD * 20.0)
	_game.player.source.hold = {"move": Vector2(0.0, 1.0)}
	await _ticks(HZ)
	_game.events.boss_defeated.emit()
	var before := {}
	for i in RIDE_S * HZ:
		if flow.state != flow.VICTORY:
			break
		if is_instance_valid(flow.lap):
			flow.start_lap()
			break
		# The player keeps looking aside from where the ball rolls just then.
		_game.camera.yaw = _sees().travel
		_look(aside)
		before = _sees()
		await physics_frame
	if not _t.check(label + " goes on after the win", flow.state in ([flow.LAP] if row.by == "lap" else [flow.STAGE, flow.BEACON]), flow.state_name()):
		return {}
	return before if _t.check(label + " still rolls", before.speed > 1.0, "%.1f m/s" % before.speed) else {}


# Said, not checked: how far the first boss stands from the middle of the picture, for a player who only holds forward.
func _finds_the_boss(label: String) -> void:
	var cam: Camera3D = _game.camera.cam
	for tenth in 31:
		if tenth % 5 == 0:
			var to: Vector3 = cam.global_basis.inverse() * (_game.ctx.boss.ship.global_position - cam.global_position)
			print("SEES %s after %.1f s: boss %.0f degrees to the right, %.0f up, %.0f m away, in the picture %s" % [label, tenth * 0.1,
				rad_to_deg(atan2(to.x, -to.z)), rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length())), to.length(), cam.is_position_in_frustum(cam.global_transform * to)])
		await _ticks(HZ / 10)
		await process_frame


func _continues(name: String) -> void:
	_game.free()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = PATH
	root.add_child(_game)
	_game.ctx.calm = true
	await _ticks(3)
	_game.camera.yaw += PI * 0.5
	if _t.check(name + " can go on", _game.flow.resume_run(), str(RunStore.new(PATH).load().get("stage"))):
		_looks_ahead(name + " looks ahead in the continued run")


func _looks_ahead(what: String) -> void:
	var seen := _sees()
	var off := _deg(seen.travel, seen.view)
	_t.check(what, seen.speed > 1.0 and absf(off) <= KEPT_DEG, "%s, %.1f m/s, %.1f off" % [_game.flow.state_name(), seen.speed, off])


# Turns the view aside. The key held is the one that pushes where the view looked before.
func _look(aside: float) -> void:
	_game.camera.yaw += deg_to_rad(aside)
	_game.player.source.hold = {"move": Vector2(0.0, 1.0).rotated(-deg_to_rad(aside))}


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


# Directions as camera yaws.
func _sees() -> Dictionary:
	var v: Vector3 = _game.player.state.velocity
	var push: Vector3 = _game.player.held_heading()
	return {"view": float(_game.camera.yaw), "travel": atan2(-v.x, -v.z), "push": atan2(-push.x, -push.z), "speed": Vector2(v.x, v.z).length()}


func _deg(from: float, to: float) -> float:
	return rad_to_deg(angle_difference(from, to))


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
