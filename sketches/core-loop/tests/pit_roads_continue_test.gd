# smoke: timeout=140s fixed-fps=60
extends SceneTree

# Continue can set the ball down beside the Pit's hoist. Then the cart roads round it are there with the hoist itself,
# under the launch picture. A ball that enters far away gets them over the next pictures.

const Continued := preload("res://tests/support/continued_run.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const T := preload("res://tests/support/t.gd")

const BESIDE := Vector3(150.0, 0.0, -120.0)
const FAR := 600.0
const SOON := 240

var _t := T.new("pit_roads_continue_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "pit_roads_continue_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(3)
	var rig = await _hoist()
	if not _t.check("the Pit stands its hoist", rig != null):
		quit(_t.verdict())
		return
	var away: float = _c.game.player.ball_position().distance_to(rig.global_position)
	_t.check("a ball that enters is far away and the roads are still being laid", away > FAR and not _roads(rig), "%.0f m" % away)
	for i in SOON:
		if _roads(rig):
			break
		await _c.frames(1)
	_t.check("they are there soon after", _roads(rig))

	var at: Vector3 = rig.global_position + BESIDE
	at.y = _c.game.ctx.terrain.height(at.x, at.z) + 1.0
	_c.game.ctx.given.take(_c.game.flow.START_AT, {"at": ParkGiven.spot(at), "facing": ParkGiven.spot(-BESIDE.normalized())})
	_c.game.flow.keep_now()
	_t.check("Continue beside the hoist", await _c.again())
	rig = await _hoist()
	if _t.check("the hoist stands again", rig != null):
		away = _c.game.player.ball_position().distance_to(rig.global_position)
		_t.check("the ball is near it", away < BESIDE.length() * 1.5, "%.0f m" % away)
		_t.check("and the roads came with it", _roads(rig))
	_c.close()
	quit(_t.verdict())


func _roads(rig) -> bool:
	return rig.has_node("Ruts")


# The hoist, as soon as it stands.
func _hoist():
	for i in SOON:
		var warden = _c.game.flow.warden
		if is_instance_valid(warden) and warden.mount_driver != null and warden.mount_driver.pit != null:
			return warden.mount_driver.pit.rig
		await _c.ticks(1)
	return null
