# smoke: timeout=240s
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# One fine step of the look, in radians.
const FINE := 0.002

# The help of the Waking: its V stands over the leaf only where it covers neither the ball nor a danger mark;
# else the lamp at the edge of the picture points at the leaf. Always one of the two, never both, no flicker.
# Read from the drawn boxes themselves, seen from all round the ball.
#
# Evidence limit: the ball is held where it is put, and nothing is drawn. No human play.

var t := T.new("waking_help_arrow_test")
var game
var boss
var ball
var f: Floors
var arrow: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	await _around()
	await _over_red()
	await _in_the_lap()
	await _steady()
	t.check("every check was reached", t.checks == 12, "%d of 12" % t.checks)
	game.free()
	quit(t.verdict())


func _fresh(phase: int, from: Vector3) -> void:
	boss.exit_arena()
	boss.enter_arena(Vector3.ZERO)
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	f = boss.floors
	if phase > 1:
		boss.jump_to_phase(phase)
	await _frames(3)
	arrow = boss.find_child("HelpArrow", true, false)
	ball.reset_to(boss.arena_center() + from + Vector3.UP * (f.floor_height(phase) + 1.0), Vector3.ZERO)
	await _frames(40)
	f.next_attack = f.age + 600.0
	# It keeps the leaf it chose on the way in.
	f.guide_leaf = -1
	f.guided = true
	await _frames(4)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _cam() -> Camera3D:
	return root.get_camera_3d()


# The drawn V on the screen.
func _drawn() -> Rect2:
	var out := Rect2()
	for bar: MeshInstance3D in arrow.find_children("*", "MeshInstance3D", true, false):
		var size := bar.get_aabb()
		for i in 8:
			var spot := _cam().unproject_position(bar.global_transform * size.get_endpoint(i))
			out = out.expand(spot) if out.has_area() else Rect2(spot, Vector2.ONE)
	return out


func _on_ball() -> bool:
	var at: Vector3 = ball.shown_position()
	var middle := _cam().unproject_position(at)
	var reach := middle.distance_to(_cam().unproject_position(at + _cam().global_basis.x * Tuning.RADIUS))
	var near := middle.clamp(_drawn().position, _drawn().end)
	return near.distance_to(middle) < reach


func _lamps() -> Array:
	return game.hud.edge_markers.markers(root.get_visible_rect().size).filter(func(m): return m.has("dir") and not m.has("head"))


func _heads() -> int:
	return game.hud.edge_markers.markers(root.get_visible_rect().size).filter(func(m): return m.has("head")).size()


func _look(way: Vector3) -> void:
	game.ctx.camera.snap(way.normalized())
	await _frames(4)


func _around() -> void:
	for phase in [1, 2, 3]:
		await _fresh(phase, Floors.spoke(1) * 5.0)
		var way: Vector3 = Floors.spoke(1)
		var stood := 0
		var led := 0
		var wrong := []
		for i in 24:
			await _look(way.rotated(Vector3.UP, TAU * i / 24.0))
			var lamps := _lamps()
			if arrow.visible:
				stood += 1
				if _on_ball() or not root.get_visible_rect().encloses(_drawn()):
					wrong.append([i, "V on the ball or cut off"])
			led += lamps.size()
			if int(arrow.visible) + lamps.size() != 1 or (not lamps.is_empty() and _heads() > 0):
				wrong.append([i, arrow.visible, lamps.size(), _heads()])
		t.check("floor %d: from every side the V or the lamp shows the leaf, never both, never on the ball" % phase, wrong.is_empty(), str(wrong))
		t.check("floor %d: the V stands ahead, the lamp leads the rest of the way round" % phase, stood >= 3 and led >= 8, "%d and %d of 24" % [stood, led])


# Seen across a mark on the floor behind it, or with one on its leaf, the V goes and the lamp comes.
func _over_red() -> void:
	await _fresh(1, Floors.spoke(1) * 3.0)
	await _look(Floors.spoke(1))
	var before := arrow.visible
	var leaf: Vector3 = boss.arena_center() + f.guide_at() + Vector3.UP * f.floor_height(1)
	var got := []
	for off: float in [0.0, 7.0]:
		var red := Telegraph.ring(game.ctx.root, game.ctx.spawner.ground, Threat.Type.INSTANT, leaf + Floors.spoke(1) * off, 4.0)
		await _frames(3)
		got.append([arrow.visible, _lamps().size()])
		red.free()
		await _frames(3)
		got.append([arrow.visible, _lamps().size()])
	t.check("clear of any danger mark it stands", before)
	t.eq("on its leaf or behind it a danger mark takes its place", got, [[false, 1], [true, 0], [false, 1], [true, 0]])


# On the leaf itself there is nothing left to point at.
func _in_the_lap() -> void:
	await _fresh(1, Floors.spoke(1) * Floors.RING)
	await _look(Floors.spoke(1))
	t.eq("on the leaf neither V nor lamp stands", [arrow.visible, _lamps().size()], [false, 0])
	f.guided = false
	await _frames(3)
	await _look(-Floors.spoke(1))
	t.eq("without help neither comes", [arrow.visible, _lamps().size()], [false, 0])


# Turned slowly away with a trembling hand it goes once.
func _steady() -> void:
	await _fresh(1, Floors.spoke(1) * 3.0)
	await _look(Floors.spoke(1))
	var changes := 0
	var last := arrow.visible
	for i in 240:
		game.ctx.camera.yaw += deg_to_rad(0.4) + 0.012 * sin(i * 2.0)
		await process_frame
		changes += int(arrow.visible != last)
		last = arrow.visible
	t.check("a trembling turn away takes it once", changes == 1 and not last, "%d changes" % changes)
	# Turned away in fine steps, the look comes to rest just where it goes, and trembles there.
	await _look(Floors.spoke(1))
	var steps := 0
	while arrow.visible and steps < 900:
		game.ctx.camera.yaw += FINE
		await process_frame
		steps += 1
	var rest: float = game.ctx.camera.yaw
	var flickers := 0
	last = arrow.visible
	for i in 120:
		game.ctx.camera.yaw = rest + FINE * (4.0 if i % 12 < 6 else -4.0)
		await process_frame
		flickers += int(arrow.visible != last)
		last = arrow.visible
	t.check("a look that trembles where it went does not bring it back and forth", steps > 10 and steps < 900 and flickers == 0,
		"%d changes after %d steps" % [flickers, steps])
