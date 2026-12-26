# smoke: timeout=600s fixed-fps=90
extends SceneTree

# The bar of a Warden never stands over the place to hit. In every park, with its fight begun, the ball stands 25, 50 and
# 80 m from him on eight sides, and the camera looks at him as it does by itself:
# (a) the bar is up and covers nothing of the place to hit, 1.5 m round its middle and never less than RADIUS_PX;
# (b) it says the name first and is a thin bar after that;
# (c) it covers it in the first park where it may not step aside, so the measure sees it.
# --stage=N plays one park only.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const BossSpot := preload("res://src/ui/boss_spot.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := 6
const METRES := [25.0, 50.0, 80.0]
const SIDES := 8
const PLACE_M := 1.5
const RADIUS_PX := 20.0
const SETTLES_S := 0.4

var _t := T.new("plate_gives_way_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _asked() -> Array:
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with("--stage="):
			return [int(arg.get_slice("=", 1))]
	return range(1, PARKS + 1)


func _seconds(s: float) -> void:
	for i in ceili(s * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(1.0e6)
	for stage: int in _asked():
		await _park(stage)
	_game.free()
	quit(_t.verdict())


func _stand(warden: Node3D, metres: float, turn: int) -> void:
	var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * turn / SIDES)
	var at := warden.global_position + way * metres
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, 1.1), Vector3.ZERO)
	_game.camera.snap(-way)
	await _seconds(SETTLES_S)


# The place to hit on the screen, or nothing where it is behind the camera.
func _place(warden: Node3D) -> Rect2:
	var cam: Camera3D = _game.camera.cam
	var at := BossSpot.spot_of(warden)
	if cam.is_position_behind(at):
		return Rect2()
	var middle := cam.unproject_position(at)
	var reach := maxf(RADIUS_PX, cam.unproject_position(at + cam.global_basis.x * PLACE_M).distance_to(middle))
	return Rect2(middle - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)


func _park(stage: int) -> void:
	var tag := "park %d: " % stage
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	while not _game.ctx.terrain.rows_ready(stage):
		await physics_frame
	await _seconds(0.7)
	var warden = _game.flow.warden
	var hud = _game.hud
	await _stand(warden, METRES[1], 0)
	if not _game.flow.engaged():
		_game.flow.open_warden_fight()
	# This one's bar waits until his first tube is lit.
	var tubes = warden.mount_driver.get("caisson") if warden.mount_driver != null else null
	if tubes != null:
		_game.player.reset_to(tubes.centre + Vector3.UP * 1.1, Vector3.FORWARD * 6.0)
		await _seconds(1.0)
		await _stand(warden, METRES[1], 0)
	if not _t.check(tag + "(premise) his bar is there", hud.boss_plate != null):
		return
	hud.boss_plate.watch(true, 0.0)
	await _seconds(0.2)
	var named := Array(hud.boss_plate.drawn_words())
	var covered := []
	var missing := 0
	var over_middle := 0
	for metres: float in METRES:
		for turn in SIDES:
			await _stand(warden, metres, turn)
			missing += int(not hud.boss_bar_up())
			var place := _place(warden)
			if hud.boss_plate.drawn_rect().intersects(place):
				covered.append("%.0f m side %d: %s over %s" % [metres, turn, hud.boss_plate.drawn_rect(), place])
			over_middle += int(hud.boss_plate.get_global_rect().intersects(place))
	print("plate: park %d, %d of %d places lie under the middle of the top" % [stage, over_middle, METRES.size() * SIDES])
	_t.eq(tag + "the bar is up all the time", missing, 0)
	_t.eq(tag + "the bar covers nothing of the place to hit", covered, [])
	_t.check(tag + "it says the name first and is thin after that", not named.is_empty() and hud.boss_plate.drawn_words().is_empty()
			and is_equal_approx(hud.boss_plate.drawn_rect().size.y, BossPlate.THIN_H), "%s, then %s" % [named, hud.boss_plate.drawn_rect()])
	if stage == 1:
		_t.check(tag + "a bar that stays in the middle would cover it", over_middle > 0)
