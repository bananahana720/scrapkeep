# smoke: solo timeout=600s fixed-fps=360
# PLANT --plant-no-care -> [no piece of a torn bolt fills the picture]
extends SceneTree

# A bolt that burns out breaks off where the ball was, and its pieces fly on (presentation/strike_glow.gd) while the
# camera drives through them. No piece gets big in the picture: near the lens it thins out to nothing. The real summit,
# the real bolt, the ball at several speeds along the arm, 60, 90 and 120 Hz.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StrikeGlow := preload("res://src/presentation/strike_glow.gd")
const T := preload("res://tests/support/t.gd")

const SUMMIT := 6
const SPEEDS := [12.0, 24.0, 36.0]
const OVER_GROUND_M := 12.0
# The thickness of a piece over its distance from the lens. The still of the fault: about 0.17.
const MOST := 0.08
const WATCH_S := 0.7

var t := T.new("strike_pieces_lens_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	StrikeGlow.minds_lens = not T.plant_active("--plant-no-care")
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.flow.enter_stage(SUMMIT, Vector3.ZERO, false)
	for i in 90:
		await physics_frame
	game.run.set_max_hp(100000.0)
	var spot: Vector3 = game.player.ball_position() + Vector3.UP * OVER_GROUND_M
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		Engine.max_physics_steps_per_frame = 8
		var worst := 0.0
		var seen := 0
		for speed: float in SPEEDS:
			var got: Vector2 = await _tear(spot, speed, hz)
			worst = maxf(worst, got.x)
			seen += int(got.y)
		t.check("%d Hz: the pieces are drawn" % hz, seen > 100, "%d" % seen)
		t.check("%d Hz: no piece of a torn bolt fills the picture" % hz, worst <= MOST, "%.3f of its distance, most %.3f" % [worst, MOST])
	StrikeGlow.reset_for_tests()
	game.free()
	quit(t.verdict())


# The thickest a piece looked, and how many pieces were drawn over all frames.
func _tear(spot: Vector3, speed: float, hz: int) -> Vector2:
	var carry = game.world.strike_field().carry
	carry.reset()
	carry.take()
	var way: Vector3 = (game.world.strike_target() - spot).slide(Vector3.UP).normalized()
	for i in hz:
		game.player.reset_to(spot, Vector3.ZERO)
		game.camera.snap(way)
		await physics_frame
	carry.tick_fuse(100.0)
	var worst := 0.0
	var seen := 0
	var at := 0.0
	while at < WATCH_S:
		game.player.reset_to(spot + way * speed * at, way * speed)
		game.camera.snap(way)
		await physics_frame
		await process_frame
		at += 1.0 / hz
		var eye: Vector3 = game.camera.cam.global_position
		for link: MeshInstance3D in game.get_node("StrikeGlow").find_children("*", "MeshInstance3D", true, false):
			if not link.is_visible_in_tree():
				continue
			seen += 1
			var half := link.global_basis.z * 0.5
			var near := Geometry3D.get_closest_point_to_segment(eye, link.global_position - half, link.global_position + half)
			worst = maxf(worst, link.global_basis.x.length() / maxf(near.distance_to(eye), 0.05))
	return Vector2(worst, seen)
