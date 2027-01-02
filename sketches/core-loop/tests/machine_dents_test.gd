# smoke: fixed-fps=60
extends SceneTree

# A hard blow of the ball leaves a dent in a big sheet, never in a wheel or a tool, nor where a wheel is fixed. It stays, it goes with the piece, and
# the next life starts whole. A shot leaves none.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")

var t := T.new("machine_dents_test")
var game: Game


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("unsafe_method_access")
func _run() -> void:
	# Without this no machine has a drawn body headless.
	EnemyClips.headless = true
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	for kind: String in MachineBody.BUILT:
		var small := await _keeps_its_dent(kind, 1.0)
		var big := await _keeps_its_dent(kind, 1.8)
		@warning_ignore("return_value_discarded")
		t.check("%s: a dent on a leader takes the same share of it" % kind, absf(big / small - 1.0) < 0.15, "%.3f against %.3f" % [big, small])
	quit(t.verdict())


func _dent_on(view: MeshInstance3D) -> Vector4:
	var dent: Variant = view.get_instance_shader_parameter("inst_dent")
	return dent if dent is Vector4 else Vector4.ZERO


# Struck once from each of eight sides. x: how near a wheel comes to the middle of a dent, in widths of the dent.
# y: how far the dent lies from the middle of the machine towards the blow, in radii; below zero is the far side.
func _from_eight_sides(machine: MachineBody, enemy: Enemy) -> Vector2:
	var nearest := INF
	var far_side := INF
	for i in 8:
		var side := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		machine.settle()
		var blow := enemy.global_position + side * enemy.radius
		machine.dent(blow, -side, enemy.radius)
		var spot := _dent_on(machine.skin)
		var middle := machine.skin.global_transform * Vector3(spot.x, spot.y, spot.z)
		var wide := spot.w * machine.skin.global_basis.get_scale().x
		far_side = minf(far_side, (middle - enemy.global_position).dot(side) / enemy.radius)
		for part: Dictionary in machine.parts():
			# The kite has no wheels. Its basket counts as one that rolls because it rolls away when it comes off.
			if part.rolls and not MachineBody.SAILS.has(machine.kind):
				var at: Transform3D = part.at
				nearest = minf(nearest, at.origin.distance_to(middle) / wide)
	machine.settle()
	return Vector2(nearest, far_side)


# How wide the dent is, in the machine's own measure.
func _keeps_its_dent(kind: String, size: float) -> float:
	var ball: Vector3 = game.player.ball_position()
	var enemy: Enemy = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(ball.x + 15.0, ball.z, 2.1))
	enemy.take_rank({"size": size})
	for i in 3:
		await physics_frame
	enemy.set_physics_process(false)
	var machine: MachineBody = enemy.get("machine")
	var struck := enemy.global_position.move_toward(ball, enemy.radius)
	var before := enemy.exchange_impact({"at": struck, "through": true, "beat": {"rank": 2, "hold": 0.0}})
	enemy.on_reaction_hit("rapid_laser", 10.0)
	var shot := _dent_on(machine.skin)
	enemy.on_reaction_hit("ram", 10.0)
	before = enemy.exchange_impact(before)
	var spot := _dent_on(machine.skin)
	var off := (machine.skin.global_transform * Vector3(spot.x, spot.y, spot.z)).distance_to(struck)
	for i in 10:
		await physics_frame
	var later := _dent_on(machine.skin)
	var told: Variant = machine.skin.get_instance_shader_parameter("inst_dent_part")
	var bent := PackedStringArray()
	var firm := false
	for part: Dictionary in machine.parts():
		var part_name: String = part.name
		var loose := machine.take_off(part_name) as MeshInstance3D
		if loose == null:
			continue
		var pieces: Array[Node] = [loose]
		pieces.append_array(loose.find_children("*", "MeshInstance3D", true, false))
		for piece: MeshInstance3D in pieces:
			if _dent_on(piece).w > 0.0:
				@warning_ignore("return_value_discarded")
				bent.append(String(piece.name))
				firm = firm or part.tool or part.rolls
		loose.free()
	machine.settle()
	var round_about := _from_eight_sides(machine, enemy)
	var welded := MachineBody.WELDED.has(kind)
	kind += " x%.1f" % size
	@warning_ignore_start("return_value_discarded")
	t.check("%s takes no dent from a shot" % kind, shot.w == 0.0)
	t.check("%s shows a dent near the blow" % kind, spot.w > 0.0 and off < enemy.radius * 2.0, "%.2f m off, %.2f m wide" % [off, spot.w])
	t.check("%s keeps it" % kind, is_equal_approx(later.w, spot.w))
	t.check("%s: the paint is told which part is bent" % kind, told != null, str(told))
	t.check("%s: one piece comes off with the dent, no wheel and no tool, or none where the body itself is bent" % kind,
			bent.size() == (0 if welded else 1) and not firm, str(bent))
	t.check("%s: no side gives way under a wheel" % kind, round_about.x > 1.5, "a wheel %.2f dent widths away" % round_about.x)
	t.check("%s: the dent stays on the struck side" % kind, round_about.y > -0.25, "%.2f of its radius towards the blow" % round_about.y)
	t.check("%s starts its next life whole" % kind, _dent_on(machine.skin).w == 0.0)
	@warning_ignore_restore("return_value_discarded")
	enemy.free()
	return spot.w
