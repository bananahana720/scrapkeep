# smoke: timeout=300s fixed-fps=90 args=--table=park
extends SceneTree

# What a beaten Warden leaves on the ball: one iron band for each Warden of the run. The new one flies in from where he fell
# and slams shut, and only then the ground breaks. It stays in the next park and goes with a new run. Nothing of it is
# solid. With reduced motion it is there at once, and nothing flies or breaks.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")
const AT := Vector2(204.0, 496.0)

var t := T.new("warden_bands_test")
var hz := Engine.physics_ticks_per_second
var game


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame
	await process_frame


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	t.eq("a new run: a bare ball", _worn(), 0)
	var flown := await _beaten(2)
	t.eq("the second park starts with the first Warden's band", flown.before, 1)
	t.eq("the Warden beaten: one more", flown.after, 2)
	t.check("it comes from him, and is seen to come", flown.far > 6.0, "%.1f m off" % flown.far)
	t.check("it is shut within a second", flown.took > 0.3 and flown.took < 1.0, "%.2f s" % flown.took)
	t.eq("it slams shut once", flown.shut, 1)
	t.check("the ground breaks when it slams, not before", flown.early == 0 and flown.broke, str(flown))
	t.check("shut, both halves lie on the ball", flown.rest < 0.01, "%.3f m" % flown.rest)
	t.eq("nothing solid came with it", _bands().find_children("*", "CollisionObject3D", true, false).size(), 0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	await _frames(10)
	t.eq("the next park: both are still there and none flies", [_worn(), _bands().closing()], [2, false])
	game.flow.retry_stage()
	await _frames(10)
	t.eq("the park begun again: both are still there", _worn(), 2)
	MotionPrefs.reduced_motion = true
	var still := await _beaten(2)
	t.eq("reduced motion: the band is there at once", [still.after, still.took], [2, 0.0])
	t.check("reduced motion: the thud comes, no ground flies", still.shut == 1 and not still.broke, str(still))
	MotionPrefs.reduced_motion = false
	game.free()
	quit(t.verdict())


func _bands() -> Node3D:
	return game.find_children("WardenBands", "", true, false)[0]


func _worn() -> int:
	return _bands().get_child_count() / 2


# The Warden of a park falls while the ball lies on the open ground.
func _beaten(park: int) -> Dictionary:
	game.flow.enter_stage(park, Vector3.ZERO, false)
	await _frames(6)
	game.player.reset_to(game.ctx.terrain.drop_point(AT.x, AT.y, 1.05))
	await _frames(hz / 2)
	var gives: Node3D = game.find_children("GroundGives", "", true, false)[0]
	var out := {"before": _worn(), "far": 0.0, "took": 0.0, "shut": 0, "early": 0, "broke": false}
	var count := func(): out.shut += 1
	game.presentation.vfx.iron_shut.connect(count)
	game.flow.unseal()
	for tick in 3 * hz:
		await physics_frame
		await process_frame
		if _bands().closing():
			out.took += 1.0 / hz
			var last: Node3D = _bands().get_child(-1)
			out.far = maxf(out.far, last.position.length())
			out.early += int(gives.visible)
		out.broke = out.broke or gives.visible
	out["after"] = _worn()
	out["rest"] = (_bands().get_child(-1) as Node3D).position.length()
	game.presentation.vfx.iron_shut.disconnect(count)
	return out
