extends "res://tests/rivet_set_piece_test.gd"

# What Rivet's cutters draw, over a whole strike and from several lenses: never more than COVER_LIMIT of the picture,
# nothing between the lens and the ball, no light where nothing was cut, and no pile of past blades. The hit volume
# painted as a solid must turn the measure red; `--plant-solid-cut` adds that paint to the whole run.

const CutterBlade := preload("res://src/combat/cutter_blade.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ScreenInk := preload("res://tools/screen_ink.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const COVER_LIMIT := 0.15
const BEAT := 2.4 / 7.0
const SPEED := 12.0
const FRAME := 1.0 / 20.0
const SOLID_CHUNK := 1500
# Offset from the ball and picture angle.
const LENSES := {
	"behind": [Vector3(-7.5, 2.0, 0.0), 65.0],
	"fast": [Vector3(-8.0, 1.5, 0.5), 88.0],
	"high": [Vector3(-8.5, 8.5, 0.0), 68.0],
	"beside": [Vector3(-3.0, 3.0, 7.0), 80.0],
	"ahead": [Vector3(8.0, 2.5, 0.0), 80.0],
}

var _plant := T.plant_active("--plant-solid-cut")
var _lens: Camera3D
var _ball := Vector3.ZERO


func _initialize() -> void:
	_t = T.new("rivet_cutter_look_test")
	_expected_checks = 33
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	await _boot()
	_lens = Camera3D.new()
	root.add_child(_lens)
	_lens.make_current()
	_kit.blade.ball_at = func(): return _ball
	for id in Kit.BEAM_PIECES:
		for aim in [Vector3(1.0, -0.05, 0.0), Vector3(0.9, -0.35, 0.4)]:
			await _strike_seen(id, aim.normalized())
	await _where_it_cuts()
	await _in_front_of_the_ball()
	_flashes()
	await _seams()
	await _calm()
	var look := CutterBlade.material()
	_t.check("danger marks and whatever stands in front win over the blade", not look.no_depth_test
		and look.render_priority < Threat.LINE_UNDER_PRIORITY and look.render_priority < Indicator.RENDER_PRIORITY)
	MotionPrefs.reset_for_tests()
	_lens.free()
	_finish()


# One strike from its first beat to the last of its light, with the ball rolling on.
func _strike_seen(id: String, aim: Vector3) -> void:
	await _fresh()
	_piece(id)
	var label := "%s %s" % [id, "level" if aim.y > -0.2 else "down and aside"]
	var target := _enemy("chaser", 14.0)
	target.set_physics_process(false)
	_hold_steps()
	var start: Vector3 = _player.ball_position()
	var worst := 0.0
	var worst_at := ""
	var over_ball := 0
	var red := 0.0
	var seen := false
	var solid := 0.0
	var beat := 0
	var landed := false
	var t := 0.0
	while t < 2.4 + CutterBlade.SWEEP + CutterBlade.SCAR_LIFE + 0.2:
		_ball = start + Vector3.RIGHT * SPEED * minf(t, 2.4)
		if beat < 6 and t >= BEAT * (beat + 1):
			beat += 1
			_aim_from(_ball, aim)
			if beat == 4:
				_kit.peak(id, _ball)
			else:
				_kit.tech(id, 1, _ball, aim, 1.0)
		if not landed and t >= 2.4:
			landed = true
			_kit.landing(id, _ball, 1.0, 1.0)
		_kit.blade.advance(FRAME)
		for name in LENSES:
			_look_from(name)
			_kit.blade.advance(0.0)
			var share := _covered(_drawn())
			seen = seen or share > 0.0
			if share > worst:
				worst = share
				worst_at = "%s at %.2f s" % [name, t]
			over_ball = maxi(over_ball, _over_ball())
			red = maxf(red, _reddest())
			if id == "foundry_cutter" and beat == 4 and _kit.blade.shapes.has("rivet_scar"):
				solid = maxf(solid, _covered(_solid(_kit.blade.shapes["rivet_scar"])))
		t += FRAME
	_t.check(label + ": the blade is seen and holds a small share of the picture", seen and worst <= COVER_LIMIT, "%.1f%% %s, limit %.0f%%" % [worst * 100.0, worst_at, COVER_LIMIT * 100.0])
	_t.eq(label + ": nothing of it lies between the lens and the ball", over_ball, 0)
	_t.check(label + ": white to pale gold, never red or orange", red < 0.2, "%.2f more red than green" % red)
	_t.check(label + ": gone when the strike is over", not _kit.blade.lit() and _mesh().get_surface_count() == 0)
	if id == "foundry_cutter":
		_t.check(label + ": the hit volume painted solid turns the measure red", solid > COVER_LIMIT, "%.1f%%" % (solid * 100.0))


# The light keeps to the sector and stops on the wall the cut stops on.
func _where_it_cuts() -> void:
	await _fresh()
	_piece("foundry_cutter")
	_ball = _player.ball_position()
	_look_from("high")
	var open := _swept()
	_t.check("in the open the blade swings to its full reach on both sides", open["far"] > Weapons.FULL_CUT_REACH - 0.5 and open["left"] > 43.0 and open["right"] > 43.0, str(open))
	_t.check("and not outside the cut", open["far"] < Weapons.FULL_CUT_REACH + 0.8 and open["left"] < 47.5 and open["right"] < 47.5, str(open))
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 30.0, 60.0)
	collision.shape = box
	wall.add_child(collision)
	_game.add_child(wall)
	wall.global_position = _ball + Vector3.RIGHT * 6.5
	await _fresh()
	_piece("foundry_cutter")
	var walled := _swept()
	_t.check("a wall stops the light where it stops the cut", walled["ahead"] > 6.0 and walled["ahead"] < 6.25 + CutterBlade.SPOT, str(walled))
	wall.queue_free()


func _swept() -> Dictionary:
	_hold_steps()
	_kit.full_cut(_ball, Vector3.RIGHT, 1.0)
	var out := {"far": 0.0, "left": 0.0, "right": 0.0, "ahead": 0.0}
	for i in 12:
		_kit.blade.advance(CutterBlade.SWEEP / 10.0)
		for v in _corners():
			var off: Vector3 = v - _ball
			var flat := Vector3(off.x, 0.0, off.z)
			out["ahead"] = maxf(out["ahead"], off.x)
			out["far"] = maxf(out["far"], flat.length())
			if flat.length() > 20.0:
				var angle := rad_to_deg(Vector3.RIGHT.signed_angle_to(flat, Vector3.UP))
				out["left"] = maxf(out["left"], angle)
				out["right"] = maxf(out["right"], -angle)
	return out


func _flashes() -> void:
	var blade := CutterBlade.new()
	root.add_child(blade)
	var line := {"origin": Vector3.ZERO, "endpoint": Vector3.RIGHT * 20.0, "width": 0.8}
	for i in 100:
		if i % 4 == 0:
			blade.beam("a", line)
		blade.advance(0.04)
	_t.check("beats faster than the limit still flash at most three times a second", blade.flashes >= 4 and blade.flashes <= 4.0 / FlashGuard.MIN_PERIOD, "%d flashes in 4 s" % blade.flashes)
	blade.free()


# What a cut leaves behind: a seam on the ground and on the machine for about a second, sparks, and light that goes out.
func _seams() -> void:
	await _fresh()
	_piece("foundry_cutter")
	_ball = _player.ball_position()
	_look_from("behind")
	_hold_steps()
	var target := _enemy("chaser", 8.0)
	target.set_physics_process(false)
	_aim_from(_ball, Vector3.RIGHT)
	_kit.tech("foundry_cutter", 1, _ball, Vector3.RIGHT, 1.0)
	_kit.blade.advance(0.03)
	_t.check("a small cut throws sparks", _kit.blade.thrown() >= CutterBlade.BITE_SPARKS, str(_kit.blade.thrown()))
	_t.check("and lights up the ground and what it hits", _lamps_lit() == 2, "%d lamps" % _lamps_lit())
	for i in 14:
		_kit.blade.advance(0.05)
	_t.eq("the light goes out with the blade", _lamps_lit(), 0)
	var ground: float = _combat.floor_at(_ball).y
	var hull: float = _combat.enemy_hull(target)
	var on_ground := 0
	var on_machine := 0
	for v in _corners():
		on_ground += int(v.y - ground < 0.4 and absf(v.z - _ball.z) < 1.0)
		on_machine += int(v.distance_to(target.global_position) < hull * 1.5 + 0.3 and v.y - ground > 0.4)
	_t.check("0.7 s later its seam still glows on the ground and on the machine", on_ground > 20 and on_machine > 20, "%d and %d corners" % [on_ground, on_machine])
	var before := _corners()
	target.global_position += Vector3.FORWARD * 3.0
	_kit.blade.advance(0.0)
	_t.check("the seam stays on the machine", before != _corners())
	var stood := target.global_position
	target.free()
	_kit.blade.advance(0.0)
	var alone := 0
	for v in _corners():
		alone += int(v.distance_to(stood) < hull * 1.5 + 0.3 and v.y - ground > 0.4)
	_t.eq("and goes with it", alone, 0)
	_kit.blade.advance(0.4)
	_t.check("after a second all of it is cold", not _kit.blade.lit())


func _lamps_lit() -> int:
	return _kit.blade.find_children("*", "OmniLight3D", false, false).filter(func(lamp): return lamp.visible and lamp.light_energy > 0.5).size()


# A cut straight at the lens: with no ball to keep clear of, the same light does cross it.
func _in_front_of_the_ball() -> void:
	await _fresh()
	_hold_steps()
	_ball = _player.ball_position()
	_look_from("ahead")
	var line := {"origin": _ball, "endpoint": _lens.global_position + Vector3.DOWN * 0.5, "width": 1.0}
	_kit.blade.beam("a", line)
	_kit.blade.advance(0.01)
	var clear := _over_ball()
	var known: Callable = _kit.blade.ball_at
	_kit.blade.ball_at = Callable()
	_kit.blade.advance(0.0)
	var blind := _over_ball()
	_kit.blade.ball_at = known
	_t.check("a cut at the lens leaves the ball free, and does not when the blade is blind to it", clear == 0 and blind > 0, "%d and %d cells" % [clear, blind])


func _calm() -> void:
	await _fresh()
	_ball = _player.ball_position()
	_look_from("high")
	MotionPrefs.reduced_motion = true
	_kit.blade.clear()
	_kit.full_cut(_ball, Vector3.RIGHT, 1.0)
	_kit.blade.advance(0.01)
	var sides := [0.0, 0.0]
	for v in _corners():
		var off: Vector3 = v - _ball
		if off.length() > 20.0:
			sides = [maxf(sides[0], off.z), maxf(sides[1], -off.z)]
	_t.check("with reduced motion the whole cut shows at once, without a swing", sides.min() > 19.0, str(sides))


# The kit and its light are stepped by hand.
func _hold_steps() -> void:
	_kit.set_physics_process(false)
	_kit.late_work = 1000000
	_view().clear()


func _aim_from(at: Vector3, aim: Vector3) -> void:
	_game.camera.set_physics_process(false)
	_game.camera.cam.sight.global_position = at
	_game.camera.cam.sight.global_basis = Basis.looking_at(aim)


func _look_from(name: String) -> void:
	_lens.fov = LENSES[name][1]
	_lens.look_at_from_position(_ball + LENSES[name][0], _ball + Vector3.UP * 0.8)


# The light that is measured.
func _view() -> Node3D:
	return _kit.blade


func _mesh() -> ImmediateMesh:
	return _view().get_child(0).mesh


func _corners() -> PackedVector3Array:
	return _mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if _mesh().get_surface_count() > 0 else PackedVector3Array()


func _reddest() -> float:
	var worst := 0.0
	if _mesh().get_surface_count() > 0:
		for color in _mesh().surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
			worst = maxf(worst, color.r - color.g)
	return worst


func _drawn() -> PackedVector3Array:
	var out := _corners()
	if _plant and _view().shapes.has(_planted_layer()):
		out.append_array(_solid(_view().shapes[_planted_layer()]))
	return out


func _planted_layer() -> String:
	return "rivet_scar"


func _solid(shape: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	for cell in shape["cells"]:
		for face in cell["faces"]:
			for i in range(1, face.size() - 1):
				out.append_array([face[0], face[i], face[i + 1]])
	return out


func _covered(corners: PackedVector3Array) -> float:
	return float(_cells(corners).size()) / float(ScreenInk.COLS * ScreenInk.ROWS)


# In chunks: ScreenInk reads a dense mesh by its corners only.
func _cells(corners: PackedVector3Array) -> Dictionary:
	var cells := {}
	for from in range(0, corners.size(), SOLID_CHUNK):
		var view := MeshInstance3D.new()
		var mesh := ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for corner in corners.slice(from, from + SOLID_CHUNK):
			mesh.surface_add_vertex(corner)
		mesh.surface_end()
		view.mesh = mesh
		root.add_child(view)
		ScreenInk.paint(view, _lens, cells)
		view.free()
	return cells


func _over_ball() -> int:
	var corners := _corners()
	var near := PackedVector3Array()
	var deep := (_ball - _lens.global_position).dot(-_lens.global_basis.z)
	for i in range(0, corners.size(), 3):
		var tri := corners.slice(i, i + 3)
		for v in tri:
			if (v - _lens.global_position).dot(-_lens.global_basis.z) < deep - Tuning.RADIUS:
				near.append_array(tri)
				break
	var held := _cells(near)
	var count := 0
	for cell in ScreenInk.circle_cells(_lens, _ball, Tuning.RADIUS):
		count += int(held.has(cell))
	return count
