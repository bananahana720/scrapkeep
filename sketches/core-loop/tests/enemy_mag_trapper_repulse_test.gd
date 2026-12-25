extends SceneTree
# smoke: fixed-fps=90 timeout=300s

# The magnet's disc draws scrap and small machines into a pile and leaves the ball alone. The reversal comes
# with 0.9 s of warning of its own, throws the pile outwards and hurts a ball that stands there. A rolling
# ball keeps its speed and line, and one that rolls into the pile first takes it along. A slam on the turning disc
# punts it at the nearest machine. The disc is thrown ahead of a ball that moves, but never into a wall, and the aim
# has no jump between a slow ball and a rolling one.
# PLANT --plant-no-wall -> [the disc stays on this side of a wall]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Palette := preload("res://src/core/palette.gd")
const MagTrapper := preload("res://src/combat/mag_trapper.gd")
const Pile := preload("res://src/combat/magnet_pile.gd")
const T := preload("res://tests/support/t.gd")

const START := Vector2(-20.0, -40.0)


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var game
var t := T.new("enemy_mag_trapper_repulse_test")
var hz := 90
var hits := []


func _initialize() -> void:
	SimClock.ticks = true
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
	hz = Engine.physics_ticks_per_second
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass


func _ground(x: float, z: float) -> Vector3:
	return game.ctx.terrain.drop_point(x, z, 1.05)


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	hits.clear()
	game.player.reset_to(_ground(START.x, START.y))
	await _frames(roundi(hz * 0.4))


func _small(at: Vector3):
	var unit = game.combat.spawn_enemy("chaser", Vector3(at.x, game.ctx.terrain.height(at.x, at.z) + 1.2, at.z))
	unit.live = func(): return false
	unit.hp = 10000.0
	unit.max_hp = 10000.0
	return unit


# A magnet beside the ball whose disc has just landed, with small machines round the disc.
func _landed(crew: Array = []) -> Dictionary:
	var at := _ground(START.x, START.y + 14.0)
	var unit = game.combat.spawn_enemy("mag_trapper", Vector3(at.x, game.ctx.terrain.height(at.x, at.z) + 1.2, at.z))
	unit.hp = 10000.0
	unit.hit_player.connect(func(amount: float, _shove: Vector3): hits.append(amount))
	unit.prime_attack()
	var small := []
	for tick in hz * 4:
		await physics_frame
		if unit.phase == unit.Phase.WARN and small.is_empty():
			for off in crew:
				small.append(_small(unit.telegraph().center + off))
		if unit.phase == unit.Phase.LIVE:
			break
	return {"unit": unit, "small": small, "at": unit.telegraph().center if unit.telegraph() != null else Vector3.INF}


static func _off(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _gathers_and_throws() -> void:
	await _clear()
	var set_up := await _landed([Vector3(9.0, 0.0, 0.0), Vector3(-6.0, 0.0, 5.0), Vector3(0.0, 0.0, -10.0)])
	var unit = set_up["unit"]
	t.check("the disc lands", unit.phase == unit.Phase.LIVE and unit.last_warn >= 0.9, "warned %.2f s" % unit.last_warn)
	var scrap = game.ctx.build.scrap
	scrap.drop_cogs(set_up["at"] + Vector3(6.0, 0.3, -3.0), 3)
	var ball: Vector3 = game.player.ball_position()
	var strayed := 0.0
	var turned := -1
	for tick in hz * 3:
		await physics_frame
		strayed = maxf(strayed, _off(game.player.ball_position(), ball))
		if unit.polarity_flips > 0:
			turned = tick
			break
	t.check("a standing ball is not moved by the field", strayed < 0.05, "%.3f m" % strayed)
	t.check("the field turns round after its gathering", turned >= roundi(hz * (MagTrapper.GATHER_S - 0.05)), "%.2f s" % (float(turned) / hz))
	var far := []
	for other in set_up["small"]:
		far.append(snappedf(_off(other.global_position, set_up["at"]), 0.1))
	var near := INF
	for other in set_up["small"]:
		near = minf(near, _off(other.global_position, ball))
	t.check("round the ball, not into it", near > 2.2, "nearest %.1f m" % near)
	t.check("the small machines are in the pile", far.all(func(d: float) -> bool: return d < Pile.PILED), str(far))
	var ring = unit.telegraph()
	t.check("the reversal has its own red ring", ring != null and ring.color.is_equal_approx(Palette.HAZARD) and is_equal_approx(ring.radius, MagTrapper.REPULSE_RADIUS), "")
	t.eq("nothing hurt until then", hits, [])
	var warned := 0
	while unit.repulse_blasts == 0 and warned < hz * 2:
		await physics_frame
		warned += 1
	t.check("0.9 s of warning before the reversal", warned >= roundi(hz * 0.9) - 1, "%.2f s" % (float(warned) / hz))
	t.eq("a ball that stands there is hurt once", hits, [MagTrapper.REPULSE_DAMAGE])
	await _frames(roundi(hz * 0.6))
	var out := []
	for i in set_up["small"].size():
		out.append(snappedf(_off(set_up["small"][i].global_position, set_up["at"]) - far[i], 0.1))
	t.check("the pile is thrown outwards", out.all(func(d: float) -> bool: return d > 2.0), "%s m further out" % [out])
	t.eq("nothing was held", game.combat.fleet.holds.catches, 0)


# How large the disc it carries is drawn: the machine body shrinks the bone of a disc it does not have.
func _disc_size(unit) -> float:
	var bones: Skeleton3D = unit.machine.skeleton
	return bones.get_bone_pose_scale(bones.find_bone("MagTopDisc")).x


# The same roll with and without a gathering magnet under it.
func _roll(at: Vector3, seconds: float) -> Array:
	game.player.reset_to(Vector3(at.x - 9.0, at.y + 1.05, at.z), Vector3(16.0, 0.0, 0.0))
	var out := []
	for tick in roundi(seconds * hz):
		await physics_frame
		out.append([game.player.ball_position(), game.player.planar_velocity()])
	return out


func _taken_along() -> void:
	await _clear()
	var set_up := await _landed([Vector3(3.0, 0.0, 1.5), Vector3(2.0, 0.0, -2.0)])
	var unit = set_up["unit"]
	var at: Vector3 = set_up["at"]
	await _frames(roundi(hz * 0.8))
	var full: float = set_up["small"][0].hp
	var with := await _roll(at, 1.2)
	t.eq("a ball that rolls into the pile takes it along", [unit.piles_taken, unit.repulse_blasts, hits], [1, 0, []])
	var gone := []
	for other in set_up["small"]:
		gone.append(snappedf(other.global_position.x - at.x, 0.1))
	t.check("the small machines fly the way it rolls", gone.all(func(d: float) -> bool: return d > 6.0) and set_up["small"][0].hp < full, "%s m on" % [gone])
	t.check("the magnet stands open without its disc", unit.recovering() and _disc_size(unit) < 0.01, "drawn at %.3f" % _disc_size(unit))
	t.check("and it is a discovery", game.combat.discovered.has("heavy_roll"), "")
	while unit.recovering():
		await physics_frame
	await _frames(2)
	t.check("a new disc is on it when it shuts", _disc_size(unit) > 0.99, "drawn at %.3f" % _disc_size(unit))
	await _clear()
	var alone := await _roll(at, 1.2)
	var off := 0.0
	var slower := 0.0
	for tick in alone.size():
		off = maxf(off, _off(with[tick][0], alone[tick][0]))
		slower = maxf(slower, (with[tick][1] - alone[tick][1]).length())
	t.check("the ball's speed and line are as without a magnet", off < 0.1 and slower < 0.2, "%.3f m and %.3f m/s off" % [off, slower])


func _rolls_past_the_reversal() -> void:
	await _clear()
	var unit = (await _landed())["unit"]
	while unit.polarity_flips == 0:
		await physics_frame
	var at: Vector3 = unit.telegraph().center
	# Along the rim of the ring, clear of the pile.
	await _frames(roundi(hz * 0.6))
	game.player.reset_to(Vector3(at.x - 4.5, at.y + 1.05, at.z + 4.4), Vector3(14.0, 0.0, 0.0))
	while unit.repulse_blasts == 0 and unit.phase == unit.Phase.LIVE:
		await physics_frame
	await _frames(3)
	var motion: Vector3 = game.player.planar_velocity()
	t.check("a rolling ball in the ring is neither hurt nor turned", hits.is_empty() and motion.x > 13.0 and absf(motion.z) < 0.2, "%s, hits %s" % [motion, hits])


func _punted() -> void:
	await _clear()
	var set_up := await _landed()
	var unit = set_up["unit"]
	var pack := [_small(set_up["at"] + Vector3(15.0, 0.0, 0.0)), _small(set_up["at"] + Vector3(17.0, 0.0, 2.0))]
	var struck := []
	unit.disc_punted.connect(func(_at: Vector3, count: int): struck.append(count))
	while unit.polarity_flips == 0:
		await physics_frame
	await _frames(5)
	game.events.slammed.emit(set_up["at"], 1.0, 1.0)
	t.eq("a slam on the turning disc punts it", [unit.disc_punts, unit.broken_by], [1, "smash"])
	await _frames(hz * 2)
	t.check("and it goes off among the nearest machines", struck.size() == 1 and int(struck[0]) >= 1 and pack[0].hp < 10000.0, str(struck))
	t.eq("the reversal never came", [unit.repulse_blasts, hits], [0, []])


func _aims() -> void:
	var jump := 0.0
	for i in 300:
		jump = maxf(jump, absf(MagTrapper.lead_for(i * 0.1 + 0.1, 1.1) - MagTrapper.lead_for(i * 0.1, 1.1)))
	t.check("the aim has no jump at any speed", jump < 0.5, "%.2f m for 0.1 m/s" % jump)
	for walled: bool in [false, true]:
		await _clear()
		var ball: Vector3 = game.player.ball_position()
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.0, 6.0, 12.0)
		shape.shape = box
		wall.add_child(shape)
		game.add_child(wall)
		wall.global_position = Vector3(ball.x + (8.0 if walled and not T.plant_active("--plant-no-wall") else 200.0), ball.y, ball.z)
		var unit = game.combat.spawn_enemy("mag_trapper", _ground(START.x, START.y + 14.0) + Vector3.UP * 0.2)
		unit.hp = 10000.0
		unit.prime_attack()
		for tick in hz * 4:
			game.player.set_velocity_now(Vector3(3.0, game.player.state.velocity.y, 0.0))
			if game.player.ball_position().x > ball.x + 1.0:
				game.player.reset_to(_ground(START.x, START.y))
			await physics_frame
			if unit.phase == unit.Phase.WARN:
				break
		var ahead: float = unit.telegraph().center.x - game.player.ball_position().x if unit.telegraph() != null else INF
		if walled:
			t.check("the disc stays on this side of a wall", ahead > 3.0 and ahead < 7.6, "%.1f m ahead, the wall 7 to 7.5 m" % ahead)
		else:
			t.check("a slow ball is led as far as it gets until the burst", absf(ahead - 11.7) < 0.6, "%.1f m ahead at 3 m/s" % ahead)
		wall.free()


func _run() -> void:
	await _boot()
	await _aims()
	await _gathers_and_throws()
	await _taken_along()
	await _rolls_past_the_reversal()
	await _punted()
	await _clear()
	game.free()
	quit(t.verdict())
