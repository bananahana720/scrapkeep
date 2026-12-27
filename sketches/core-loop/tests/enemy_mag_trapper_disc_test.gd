extends SceneTree
# smoke: fixed-fps=90 timeout=300s

# PLANT --plant-disc-on-mark -> [the disc never lies in the ball]
# PLANT --plant-red-pile -> [no red on the floor while it gathers]
# PLANT --plant-no-rim -> [a cream rim shows where to roll in]
# PLANT --plant-early-arm -> [the arm stays up until the disc is out from under it]
# PLANT --plant-amber-punt -> [a disc sent back is teal]
# PLANT --plant-bare-arm -> [the disc hangs on the arm again after]

# The magnet's disc has no solid, so a ball that stands or rolls slowly never has it in its body: it lands
# beside a standing ball and goes down into the floor under one that rolls over it. The ball feels nothing.
# While the disc lies there a cream rim shows where a fast ball takes the pile along, and nothing is red
# until the reversal warns. One disc is drawn at a time: on the arm, or thrown; after the blow it hangs there again.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Palette := preload("res://src/core/palette.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const START := Vector2(-20.0, -40.0)
# What you touch is what you see, to this distance.
const IN_BALL := 0.4
const OUT_FROM_UNDER := 1.0
const SLOW := 6.0
const BALL := 1.05


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var game
var t := T.new("enemy_mag_trapper_disc_test")
var hz := 90


func _initialize() -> void:
	SimClock.ticks = true
	EnemyClips.headless = true
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_trapper")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass


func _ground(x: float, z: float) -> Vector3:
	return game.ctx.terrain.drop_point(x, z, BALL)


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	game.player.reset_to(_ground(START.x, START.y))
	await _frames(roundi(hz * 0.4))


func _magnet():
	var at := _ground(START.x, START.y + 14.0)
	var unit = game.combat.spawn_enemy("mag_trapper", Vector3(at.x, game.ctx.terrain.height(at.x, at.z) + 1.2, at.z))
	unit.hp = 10000.0
	unit.prime_attack()
	return unit


func _disc(unit) -> MeshInstance3D:
	var mark = unit.telegraph()
	return mark.find_child("DeployedDisc", true, false) if mark != null else null


# How far the drawn disc reaches into the drawn ball: the disc as the flat cylinder that its mesh fills.
func _in_ball(disc: MeshInstance3D) -> float:
	var box := disc.mesh.get_aabb()
	var turn := disc.global_transform
	var scale := turn.basis.get_scale()
	var ball: Vector3 = turn.basis.orthonormalized().inverse() * (game.player.shown_position() - turn * box.get_center())
	var wide := box.size.x * 0.5 * scale.x
	var high := box.size.y * 0.5 * scale.y
	var flat := maxf(Vector2(ball.x, ball.z).length() - wide, 0.0)
	return BALL - Vector2(flat, maxf(absf(ball.y) - high, 0.0)).length()


# One throw at a ball that stands, or is sent slowly over the disc when `send` says so.
func _throw(send: String) -> Dictionary:
	await _clear()
	var unit = _magnet()
	var out := {"deepest": -INF, "when": "", "seen": 0, "strayed": 0.0, "blasts": 0, "over": INF, "tier": SpeedTier.WALK}
	var rest: Vector3 = game.player.ball_position()
	var sent := false
	var turned := 0
	var hung := Vector3.INF
	for tick in hz * 6:
		await physics_frame
		var disc := _disc(unit)
		var due := false
		match send:
			"falling":
				# It hangs over the place where it will lie: the ball gets there as it drops.
				if unit.phase == unit.Phase.WARN and disc != null:
					due = Vector2(disc.global_position.x - hung.x, disc.global_position.z - hung.z).length() < 0.001
					hung = disc.global_position
			"lying":
				due = unit.phase == unit.Phase.LIVE
			"turning":
				turned += 1 if unit.polarity_flips > 0 else 0
				due = turned == 1
		if due and not sent:
			sent = true
			var goal := disc.global_position
			var from := goal - Vector3.RIGHT * float({"falling": 1.6, "lying": 5.0, "turning": 3.0}[send])
			game.player.reset_to(_ground(from.x, goal.z), Vector3(SLOW, 0.0, 0.0))
			continue
		if send == "stands" and disc != null:
			out["strayed"] = maxf(out["strayed"], game.player.ball_position().distance_to(rest))
		if sent:
			out["tier"] = maxi(out["tier"], game.player.speed_tier())
		if disc != null:
			if T.plant_active("--plant-disc-on-mark") and unit.phase == unit.Phase.LIVE:
				disc.global_position = game.player.shown_position() + Vector3.DOWN * BALL
			var deep := _in_ball(disc)
			out["seen"] += 1
			if sent or send == "stands":
				var ball: Vector3 = game.player.shown_position()
				out["over"] = minf(out["over"], Vector2(ball.x - disc.global_position.x, ball.z - disc.global_position.z).length())
			if deep > out["deepest"]:
				out["deepest"] = deep
				out["when"] = "falling" if unit.phase == unit.Phase.WARN else ("turning" if unit.polarity_flips > 0 else "lying")
		if unit.repulse_blasts > 0:
			break
	out["blasts"] = unit.repulse_blasts
	return out


func _never_in_the_ball() -> void:
	for send in ["stands", "falling", "lying", "turning"]:
		var got := await _throw(send)
		var who := "%d Hz, %s: " % [hz, "a standing ball" if send == "stands" else "a slow ball while the disc is " + send]
		t.check(who + "the disc never lies in the ball", got["seen"] > hz and got["deepest"] <= IN_BALL,
			"%.2f m deep in %d frames (%s)" % [got["deepest"], got["seen"], got["when"]])
		if send == "stands":
			t.check(who + "it is not moved", got["strayed"] < 0.05 and got["blasts"] == 1, "%.3f m, %d reversals" % [got["strayed"], got["blasts"]])
		else:
			t.check(who + "it really rolls over the disc, slowly", got["over"] < 0.6 and got["tier"] == SpeedTier.WALK, "%.2f m from its middle, speed tier %d" % [got["over"], got["tier"]])


func _cream_until_it_warns() -> void:
	await _clear()
	var unit = _magnet()
	while unit.phase != unit.Phase.LIVE:
		await physics_frame
	await physics_frame
	var red := 0
	var rim := 0
	var lying := 0
	while unit.polarity_flips == 0 and unit.phase == unit.Phase.LIVE:
		var mark = unit.telegraph()
		if T.plant_active("--plant-red-pile"):
			mark.light().visible = true
		if T.plant_active("--plant-no-rim"):
			mark.find_child("RollInRim", true, false).visible = false
		lying += 1
		var shown = mark.find_child("RollInRim", true, false)
		if shown != null and shown.is_visible_in_tree() and shown.get_active_material(0).albedo_color.is_equal_approx(Palette.LEDGER_CREAM):
			rim += 1
		if _red_floor(mark):
			red += 1
		await physics_frame
	t.check("%d Hz: no red on the floor while it gathers" % hz, red == 0 and lying > hz, "%d of %d frames" % [red, lying])
	t.check("%d Hz: a cream rim shows where to roll in" % hz, rim == lying, "%d of %d frames" % [rim, lying])
	await physics_frame
	t.check("%d Hz: the reversal's red is back" % hz, unit.polarity_flips == 1 and _red_floor(unit.telegraph()), "")


# The light and the painted marks of the magnet's own mark, and the light that a blow leaves where it lands.
func _red_floor(mark) -> bool:
	if mark.painter() != null and mark.painter().visible:
		return true
	return root.find_children("*", "MeshInstance3D", true, false).any(func(node: Node) -> bool:
		return node.get_script() == GroundLight and node.is_visible_in_tree())


func _hanger(unit) -> Vector3:
	var bones: Skeleton3D = unit.machine.skeleton
	return bones.global_transform * bones.get_bone_global_pose(bones.find_bone("MagStack")).origin


# The disc hangs from the arm by a hub and three legs: they must not come down through it.
func _arm_waits() -> void:
	await _clear()
	var unit = _magnet()
	while _disc(unit) == null:
		await physics_frame
	if T.plant_active("--plant-early-arm"):
		unit.machine.throw_at(1.0 - unit.FLIGHT_S / unit.warn_seconds)
	var up := _hanger(unit)
	var from := _disc(unit).global_position
	var sagged := 0.0
	var near := 0
	while unit.phase == unit.Phase.WARN:
		await physics_frame
		var disc := _disc(unit)
		if disc != null and disc.global_position.distance_to(from) < OUT_FROM_UNDER:
			near += 1
			sagged = maxf(sagged, up.y - _hanger(unit).y)
	await _frames(3)
	var down: float = up.y - _hanger(unit).y
	t.check("%d Hz: the arm stays up until the disc is out from under it" % hz, near > 0 and sagged < 0.05 and down > 0.3,
		"%.2f m down in the first %d frames, %.2f m at the end" % [sagged, near, down])


func _sent_back_teal() -> void:
	await _clear()
	var unit = _magnet()
	while unit.polarity_flips == 0:
		await physics_frame
	await _frames(5)
	game.events.slammed.emit(unit.telegraph().center, 1.0, 1.0)
	var puck = root.find_child("PuntedDiscMesh", true, false)
	var tint: Color = puck.material_override.albedo_color if puck != null else Color.BLACK
	if T.plant_active("--plant-amber-punt"):
		tint = Palette.AMBER
	t.check("%d Hz: a disc sent back is teal" % hz, tint.is_equal_approx(Palette.ARC), str(tint))


# The blow ends by itself, by a slam that sends the disc back, or by a slam while the disc is still in the air.
func _back_on_the_arm(ends: String) -> void:
	await _clear()
	var unit = _magnet()
	var body = unit.machine
	var hung: bool = body.shows_load()
	var out := 0
	var twice := 0
	var ended := false
	for tick in hz * 12:
		await physics_frame
		if _disc(unit) != null:
			out += 1
			twice += 1 if body.shows_load() else 0
			var due: bool = unit.polarity_flips > 0 if ends == "a slam" else (ends == "a stop in the air" and out == 3)
			if due and ends == "a slam":
				game.events.slammed.emit(unit.telegraph().center, 1.0, 1.0)
			elif due:
				unit.stagger()
		elif out > 0 and unit.phase != unit.Phase.WARN and unit.phase != unit.Phase.LIVE:
			ended = true
			break
	if T.plant_active("--plant-bare-arm"):
		body.show_load(0.0)
	var who := "%d Hz, ended by %s: " % [hz, ends]
	t.check(who + "the disc is drawn once, on the arm or thrown", hung and out > 0 and twice == 0, "hung %s, %d frames out, %d of them twice" % [hung, out, twice])
	t.check(who + "the disc hangs on the arm again after", ended and body.shows_load(), "ended %s" % ended)


func _run() -> void:
	await _boot()
	for rate in RATES:
		hz = rate
		Engine.physics_ticks_per_second = rate
		await _never_in_the_ball()
		await _cream_until_it_warns()
		await _arm_waits()
		await _sent_back_teal()
		for ends: String in ["itself", "a slam", "a stop in the air"]:
			await _back_on_the_arm(ends)
	await _clear()
	EnemyClips.headless = false
	game.free()
	quit(t.verdict())
