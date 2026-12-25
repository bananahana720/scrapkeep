# smoke: solo timeout=400s fixed-fps=360
extends SceneTree

# Whoever meets a single enemy is attacked by it within a few seconds, from whichever side it comes and whether
# the ball lies still, creeps in rounds or rolls by. The first warning counts, not the blow, and for a ball that
# rolls by a jump out of its way counts as well: it goes past again every few seconds.
# "walled" is a still ball with a block between the two: whoever stands pressed against it goes round it.
# --only=chaser or --only=splitter_pod runs one kind, --ball=still, creeps, rolls or walled one way they meet.
# --half=1 or 2 runs four of the eight sides, --from=135 only that one.
# PLANT --plant-stands-about -> [chaser, ball still: every one of them attacks soon]
# PLANT --plant-never-goes-round -> [chaser, ball walled: every one of them attacks soon]
# PLANT --plant-spots-in-line -> [chaser, ball walled: every one of them attacks soon]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const ViewSeeker := preload("res://src/combat/view_seeker.gd")
const T := preload("res://tests/support/t.gd")

const KINDS := ["chaser", "splitter_pod"]
const SIDES := 8
const FROM_M := 14.0
const SOON_S := 5.0
# A ball that rolls by gives it a second pass, a block in between costs it the way round.
const LATER_S := {"rolls": 7.0, "walled": 7.0}
const WATCH_S := 10.0
const BEFORE_S := 1.5
const STARTS := ["gather", "windup", "warn"]
# How the ball moves: its pace and the round it rolls, or straight on.
const WAYS := {"still": [0.0, 1.0], "creeps": [3.0, 6.0], "rolls": [14.0, INF], "walled": [0.0, 1.0]}
# It rolls by this far beside the enemy, comes from this far and turns back after this long.
const BY_M := 4.0
const ROLLS_FROM_M := 28.0
const BACK_S := 4.0
# It stands this far from the ball, a little askew, once turned to the left and once to the right.
const BLOCK := Vector3(6.0, 3.0, 1.5)
const BLOCK_M := 10.4
const BLOCK_ASKEW := 0.3


# Ends its way round just outside the reach of the ball's way out and in line with it. It never takes the other side.
class SpotsInLine extends ViewSeeker:
	func _shut(at: Vector3, _nearer: Vector3) -> bool:
		_failed = 0
		return LandingBook.in_exit(at)


var _t := T.new("lone_attack_test")
var _game
var _yard
var _block: StaticBody3D


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.YARD_TABLE
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	_yard = Yard.hook(_game, "one_chaser")
	_game.player.source = Intent.Scripted.new()
	while _yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(99999.0)
	for kind in KINDS:
		if not _asked("--only=", kind):
			continue
		for way in WAYS:
			if not _asked("--ball=", way):
				continue
			var waits: Array[float] = []
			# Two from each side: one circles the ball to the left, the next to the right.
			for i in 2 * SIDES:
				if not _asked("--half=", "1" if i < SIDES else "2") or not _asked("--from=", str(floori(i * 0.5) * 360 / SIDES)):
					continue
				waits.append(await _meet(kind, way, TAU * floorf(i * 0.5) / SIDES, BLOCK_ASKEW if i % 4 < 2 else -BLOCK_ASKEW))
			print("lone_attack %s, ball %s: seconds to the first warning %s" % [kind, way, waits.map(func(s): return "%.1f" % s)])
			_t.check("%s, ball %s: every one of them attacks soon" % [kind, way], waits.max() <= float(LATER_S.get(way, SOON_S)),
				"longest %.1f s" % waits.max())
	quit(_t.verdict())


func _asked(flag: String, part: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(flag):
			return arg.trim_prefix(flag) == part
	return true


func _meet(kind: String, way: String, bearing: float, askew: float) -> float:
	if is_instance_valid(_block):
		_block.free()
	for group in ["enemy", "enemy_shot", "telegraph"]:
		for node in get_nodes_in_group(group):
			node.free()
	var hz := float(Engine.physics_ticks_per_second)
	var pace: float = WAYS[way][0]
	var rounds: float = WAYS[way][1]
	var player = _game.player
	var mid := Vector3(YardMap.MIDDLE.x, 0.0, YardMap.MIDDLE.y)
	var out := Vector3(sin(bearing), 0.0, cos(bearing))
	var heading := out if way == "rolls" else Vector3.BACK
	var starts := mid - out * pace * BEFORE_S if way == "rolls" else mid
	player.reset_to(_game.ctx.terrain.drop_point(starts.x, starts.z, 1.0))
	# The ball does what it does for a while before anybody comes.
	for i in roundi(BEFORE_S * hz):
		heading = _drive(player, heading, pace, rounds, hz)
		await physics_frame
	var ball: Vector3 = player.ball_position()
	var at := ball + out * FROM_M
	if way == "rolls":
		at = ball + out * ROLLS_FROM_M + out.cross(Vector3.UP) * BY_M * signf(askew)
	if way == "walled":
		_block = _put_block(ball + (at - ball).normalized() * BLOCK_M, bearing + askew)
		await physics_frame
	var enemy: Node3D = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(at.x, at.z, 1.8))
	enemy.hp = 1.0e6
	if T.plant_active("--plant-spots-in-line"):
		enemy.view_seeker = SpotsInLine.new()
	for i in roundi(WATCH_S * hz):
		if way == "rolls" and i > 0 and i % roundi(BACK_S * hz) == 0:
			heading = -heading
		heading = _drive(player, heading, pace, rounds, hz)
		if T.plant_active("--plant-stands-about"):
			enemy.set_meta(AttackBudget.CLOCKED_OUT_META, Engine.get_physics_frames() + 10)
		if T.plant_active("--plant-never-goes-round"):
			enemy.way_round.stop()
		await physics_frame
		if not is_instance_valid(enemy) or enemy.is_dead():
			print("  %s from %.0f deg, ball %s: gone after %.1f s" % [kind, rad_to_deg(bearing), way, i / hz])
			return WATCH_S
		if enemy.state_name() in STARTS or way == "rolls" and enemy.state_name() == "aside":
			return i / hz
		if i % roundi(2.0 * hz) == roundi(2.0 * hz) - 1:
			var here := enemy.global_position
			ball = player.ball_position()
			print("  %s from %.0f deg, ball %s at %.1f s: %s, %.1f m off and %.1f m above, floor %s, moves %.1f m/s, knocked %s, slow %s, stopped %s, in the way out %s, booked %s, waits in line %s" % [
				kind, rad_to_deg(bearing), way, (i + 1) / hz, enemy.state_name(), Vector2(here.x - ball.x, here.z - ball.z).length(), here.y - ball.y,
				enemy.is_on_floor(), enemy.velocity.length(), enemy.is_knocked(), LandingBook.slow(), LandingBook.stopped(), LandingBook.in_exit(here),
				LandingBook.entry_of(enemy).get("tick", INF) - LandingBook.now(), enemy.is_in_group(AttackBudget.WAITING)])
	return WATCH_S


func _put_block(at: Vector3, yaw: float) -> StaticBody3D:
	var box := BoxShape3D.new()
	box.size = BLOCK
	var shape := CollisionShape3D.new()
	shape.shape = box
	var block := StaticBody3D.new()
	block.add_child(shape)
	_game.add_child(block)
	block.global_position = Vector3(at.x, _game.ctx.terrain.drop_point(at.x, at.z, 0.0).y + BLOCK.y * 0.5, at.z)
	block.rotation.y = yaw
	return block


# A round at one pace. Standing still it is left alone, so blows may push it.
func _drive(player, heading: Vector3, pace: float, rounds: float, hz: float) -> Vector3:
	if pace <= 0.0:
		return heading
	var on := heading.rotated(Vector3.UP, pace / rounds / hz)
	player.set_velocity_now(on * pace + Vector3.UP * player.state.velocity.y)
	return on
