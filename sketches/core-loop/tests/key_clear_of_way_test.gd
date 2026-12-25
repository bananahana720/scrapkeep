# smoke: solo timeout=900s fixed-fps=360
# PLANT --plant-anywhere -> [the boost key never lies on the arrow]
extends SceneTree

# In a red mark the arrow on the floor shows the way out (way_out_paint.gd) and the big boost key at the ball says what to
# press. The key takes a place clear of the arrow when it comes up, whichever way the camera looks, and keeps that place.
# A real Game on stage 1, a red ring and a booked hit on a ball that stands, the camera turned in steps of 15 degrees,
# at 60, 90 and 120 Hz.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const WARN := 1.4
const RING_M := 6.0
# The key asks for a press that leads out, so it is there only this near to where the camera looks.
const TURNS := [-45, -30, -15, 0, 15, 30, 45]
const AT_LEAST := 5
const ROLLS := 20.0

var _t := T.new("key_clear_of_way_test")
var _game
var _frame := _LastInFrame.new()


# Runs last in every frame. Before that the camera may stand where its arm's physics put it, a place nobody sees.
class _LastInFrame extends Node:
	signal ended

	func _init() -> void:
		process_priority = 4096

	func _process(_delta: float) -> void:
		ended.emit()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	KeyGlyphs.clears_arrow = not T.plant_active("--plant-anywhere")
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	root.add_child(_frame)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _ticks(3)
	_game.world.process_mode = Node.PROCESS_MODE_DISABLED
	var spot := _level_spot()
	if _t.check("stage 1 has an open floor", spot.is_finite()):
		for hz: int in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			Engine.max_physics_steps_per_frame = 8
			await _turns(spot, hz)
	KeyGlyphs.reset_for_tests()
	# Not from inside the frame's own signal.
	await _ticks(1)
	_frame.free()
	_game.free()
	quit(_t.verdict())


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _level_spot() -> Vector3:
	var land = _game.ctx.terrain
	var space: PhysicsDirectSpaceState3D = _game.player.get_world_3d().direct_space_state
	for z in range(20, 140, 4):
		for x in range(-100, 101, 2):
			var at := Vector3(x, land.height(x, z), z)
			var level := true
			for k in 8:
				var off := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 8) * 6.0
				level = level and absf(land.height(x + off.x, z + off.z) - at.y) < 0.3
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12.0, at + Vector3.DOWN, 1))
			if level and not hit.is_empty() and absf(hit["position"].y - at.y) < 0.2:
				return at + Vector3.UP * (Tuning.RADIUS + 0.05)
	return Vector3.INF


func _turns(spot: Vector3, hz: int) -> void:
	var keys := 0
	var covered := {}
	var jumped := {}
	for turn: int in TURNS:
		var look := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(turn))
		# A ball that rolls ends the last attack, so the key chooses anew; then it stands.
		for i in hz * 2:
			_game.player.reset_to(spot, look * ROLLS if i < hz else Vector3.ZERO)
			_game.camera.snap(look)
			await physics_frame
		var mark: Node3D = Telegraph.ring(_game.combat, _game.ctx.terrain, Threat.Type.INSTANT, spot - Vector3.RIGHT * 2.5, RING_M)
		var striker := Node3D.new()
		_game.add_child(striker)
		striker.global_position = spot + Vector3(0.0, 1.0, 9.0)
		LandingBook.claim(striker, WARN)
		var first := Rect2()
		for i in int(hz * WARN * 0.8):
			mark.set_progress(i / (hz * WARN))
			_game.player.reset_to(spot)
			_game.camera.snap(look)
			await physics_frame
			await _frame.ended
			var key := _boost_key()
			var arrow := _painted()
			if not key.has_area() or not arrow.has_area():
				continue
			if not first.has_area():
				first = key
				keys += 1
			if key.intersects(arrow):
				covered[turn] = "%.0f %% of the arrow" % (key.intersection(arrow).get_area() / arrow.get_area() * 100.0)
			if absf(key.get_center().x - first.get_center().x) > key.size.x * 0.5:
				jumped[turn] = "%s to %s" % [first, key]
		LandingBook.cancel(striker)
		mark.free()
		striker.free()
	var label := "%d Hz: " % hz
	_t.check(label + "the key comes up beside the arrow", keys >= AT_LEAST, "%d of %d turns" % [keys, TURNS.size()])
	_t.eq(label + "the boost key never lies on the arrow", covered, {})
	_t.eq(label + "it keeps the side it came up on", jumped, {})


func _boost_key() -> Rect2:
	var keys = _game.hud.key_glyphs
	var at: int = Array(keys.shown_verbs()).find("boost")
	if keys.urgent != "boost" or at < 0 or keys.last_rects().is_empty():
		return Rect2()
	return keys.last_rects()[0]


# What is painted on the floor now, on the screen.
func _painted() -> Rect2:
	var paint: MeshInstance3D = _game.combat.near_miss.get_node("WayOutPaint")
	var box := Rect2()
	if not paint.visible or paint.mesh.get_surface_count() == 0:
		return box
	for corner: Vector3 in paint.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var on: Vector2 = _game.camera.cam.unproject_position(corner)
		box = box.expand(on) if box.has_area() else Rect2(on, Vector2.ONE)
	return box
