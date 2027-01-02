extends SceneTree
# smoke: fixed-fps=90 timeout=300s
# PLANT --plant-slowed -> [pit_jaw takes no speed from a ball at 12 m/s]: every machine halves the ball's speed

# Rolls the ball through the middle of each machine's own attack: standing, at 12 and at 25 m/s,
# and next to it the same roll with nobody there. Prints one row per roll.
# Every kind must leave the ball's speed and line alone, but the NOWHERE ones: they still hold a ball, and no world has
# them (roster.gd, "world": 0). One that gets a world leaves that list, and then has to let the ball roll.
# Of those five it only asks that they attack. With "table" after "--" it rolls the ball through them as well, and then
# prints a second table: each machine aims for itself at a ball rolling past. Neither judges anything, and both take minutes.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const Roster := preload("res://src/combat/roster.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

# How far beside the ball's line each machine stands, and how high the ball flies for the one that nets the air.
const KINDS := {
	"pit_jaw": {"beside": 8.0},
	"mag_trapper": {"beside": 12.0},
	"hooker": {"beside": 13.0, "cable": true},
	"winch_drone": {"beside": 10.0, "cable": true},
	"anchor_crew": {"beside": 10.0, "cable": true},
	"ramp_flipper": {"beside": 10.0},
	"boom_tender": {"beside": 5.0},
	"netcaster": {"beside": 12.0, "height": 5.0},
	"bola_thrower": {"beside": 15.0},
	"gyro_jammer": {"beside": 10.0},
	"catch_trap": {"beside": 10.0},
	"swatter": {"beside": 5.0},
}
const NOWHERE := ["netcaster", "bola_thrower", "gyro_jammer", "catch_trap", "swatter"]
const SPEEDS := [0.0, 12.0, 25.0]
const PASSING := [4.0, 8.0, 12.0, 25.0]
const MIDDLE := Vector2(0.0, -40.0)
const RUN_UP_S := 0.5
const BEFORE_S := 0.2
const AFTER_S := 1.0
const WATCH_S := 4.0
const WAIT_S := 8.0
const SPEED_SLACK := 0.5
const TURN_SLACK := 3.0


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var t := T.new("ball_never_held_test")
var game
var hz := 90
var hurt := 0.0


# The machines this run judges: those without a cable. ball_never_held_cable_test.gd takes all the others, so that
# neither takes long.
func _kinds() -> Array:
	return KINDS.keys().filter(func(kind: String) -> bool: return not _in_second_half(kind))


func _in_second_half(kind: String) -> bool:
	var row: Dictionary = KINDS[kind]
	return row.has("cable") or kind in NOWHERE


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
	var yard = Yard.hook(game, "one_hooker")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	hz = Engine.physics_ticks_per_second
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	game.events.player_hit.connect(func(amount: float, _source: String): hurt += amount)


func _clear() -> void:
	game.ctx.calm = true
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _frames(roundi(hz * 0.2))
	game.combat.fleet.holds.clear()
	game.run.hp = 99999.0
	hurt = 0.0


func _ground(x: float, z: float, up := 0.0) -> Vector3:
	var at: Vector3 = game.ctx.terrain.drop_point(x, z, 1.05)
	return at + Vector3.UP * up


func _spawn(kind: String, x: float):
	var at := _ground(x, MIDDLE.y + float(KINDS[kind]["beside"]))
	at.y = game.ctx.terrain.height(at.x, at.z) + 1.2
	return game.combat.spawn_enemy(kind, at)


# Where the ball has to start so that it is over the middle `RUN_UP_S` later.
func _launch(speed: float, high: float) -> void:
	var rise := 0.0
	var gravity: float = game.player.tuning.f("gravity")
	if high > 0.0:
		rise = gravity * RUN_UP_S
		high = maxf(0.2, high - gravity * RUN_UP_S * RUN_UP_S * 0.5)
	if speed > 0.0 or high > 0.0:
		game.player.reset_to(_ground(MIDDLE.x - speed * RUN_UP_S, MIDDLE.y, high), Vector3(speed, rise, 0.0))


# The machine, once it attacks the ball that stands in front of it. Null if it never does.
func _attacker(kind: String) -> Variant:
	await _clear()
	game.player.reset_to(_ground(MIDDLE.x, MIDDLE.y))
	await _frames(roundi(hz * 0.4))
	if kind == "nobody":
		return null
	var unit = _spawn(kind, MIDDLE.x)
	await _frames(2)
	unit.hp = 100000.0
	game.ctx.calm = false
	var waited := 0
	while unit.phase == unit.Phase.ROAM and waited < hz * WAIT_S:
		unit.prime_attack()
		await physics_frame
		waited += 1
	return unit if unit.phase != unit.Phase.ROAM else null


@warning_ignore_start("unsafe_method_access")
func _halve_speed() -> void:
	game.player.reset_to(game.player.ball_position(), game.player.planar_velocity() * 0.5)
@warning_ignore_restore("unsafe_method_access")


func _roll(kind: String, speed: float, high := 0.0) -> Dictionary:
	var unit: Node3D = await _attacker(kind)
	var lead := RUN_UP_S
	if kind != "nobody":
		if unit == null:
			return {}
		lead = unit.call(&"attack_lead", game.player.ball_position() - unit.global_position)
	var ticks := 0
	while ticks < roundi((lead - RUN_UP_S) * hz):
		await physics_frame
		ticks += 1
	_launch(speed, high)
	await _frames(roundi((RUN_UP_S - BEFORE_S) * hz))
	var out := {"before": game.player.planar_velocity().length(), "held": 0.0, "hurt": 0.0, "rise": 0.0, "low": INF, "caught": 0}
	var floor_y: float = game.player.ball_position().y
	var line_after := Vector3.ZERO
	for tick in roundi((WATCH_S if unit != null else BEFORE_S + AFTER_S) * hz):
		await physics_frame
		if unit != null and tick == roundi(BEFORE_S * hz) and T.plant_active("--plant-slowed"):
			_halve_speed()
		var velocity: Vector3 = game.player.planar_velocity()
		var since := float(tick + 1) / hz - BEFORE_S
		if unit != null and is_instance_valid(unit) and game.combat.fleet.holds.held(unit):
			out["held"] += 1.0 / hz
		if since <= AFTER_S:
			out["low"] = minf(out["low"], velocity.length())
			out["rise"] = maxf(out["rise"], game.player.ball_position().y - floor_y)
			out["after"] = velocity.length()
			line_after = velocity
	out["line"] = line_after
	out["hurt"] = hurt
	if unit != null and is_instance_valid(unit):
		out["caught"] = unit.get(&"caught")
	return out


func _turned(row: Dictionary, bare: Dictionary) -> float:
	var line: Vector3 = row["line"]
	var straight: Vector3 = bare["line"]
	return rad_to_deg(line.angle_to(straight)) if line.length() > 0.5 and straight.length() > 0.5 else 0.0


func _holders_stand_nowhere() -> void:
	for kind: String in Roster.ROWS:
		var row: Dictionary = Roster.ROWS[kind]
		if row.get("holds", false):
			var _ok := t.check("%s can hold a ball, so no world has it" % kind, int(row["world"]) == 0, "world %s" % row["world"])


func _through_the_middle() -> void:
	print("held | kind | ball m/s | caught | held s | speed 0.2 s before | speed 1 s after | same roll, nobody there | lowest | turned deg | up m | hurt")
	var alone := {}
	for kind: String in _kinds():
		if kind in NOWHERE and not T.plays("table", false):
			var _ok := t.check("%s attacks a ball in front of it" % kind, await _attacker(kind) != null, "within %.0f s" % WAIT_S)
			continue
		var high := float(KINDS[kind].get("height", 0.0))
		for speed in SPEEDS:
			var roll := [speed, high]
			if not alone.has(roll):
				alone[roll] = await _roll("nobody", speed, high)
			var bare: Dictionary = alone[roll]
			var row: Dictionary = await _roll(kind, speed, high)
			if row.is_empty():
				t.check("%s attacks a ball in front of it" % kind, false, "no attack within %.0f s" % WAIT_S)
				break
			var turned := _turned(row, bare)
			print("held | %s | %.0f | %d | %.2f | %.1f | %.1f | %.1f | %.1f | %.0f | %.1f | %.0f" % [kind, speed, row["caught"], row["held"],
				row["before"], row["after"], bare["after"], row["low"], turned, row["rise"], row["hurt"]])
			if kind in NOWHERE:
				continue
			t.check("%s never holds a ball at %.0f m/s" % [kind, speed], row["caught"] == 0 and row["held"] == 0.0, "%d times, %.2f s" % [row["caught"], row["held"]])
			if speed > 0.0:
				t.check("%s takes no speed from a ball at %.0f m/s" % [kind, speed], row["after"] >= bare["after"] - SPEED_SLACK, "%.1f against %.1f" % [row["after"], bare["after"]])
				t.check("%s does not turn a ball at %.0f m/s" % [kind, speed], turned <= TURN_SLACK, "%.1f degrees" % turned)


func _rolling_past() -> void:
	print("past | kind | ball m/s | attacks | ball from the middle of the mark when it strikes, m | caught | held s | hurt")
	for kind: String in _kinds():
		for speed in PASSING:
			await _clear()
			var unit = _spawn(kind, MIDDLE.x)
			await _frames(2)
			unit.hp = 100000.0
			game.ctx.calm = false
			unit.prime_attack()
			var high := float(KINDS[kind].get("height", 0.0))
			game.player.reset_to(_ground(MIDDLE.x - speed * 0.8, MIDDLE.y, high), Vector3(speed, 0.0, 0.0))
			var held := 0.0
			var off := -1.0
			var was: int = unit.phase
			for tick in roundi(WATCH_S * hz):
				await physics_frame
				if not is_instance_valid(unit):
					break
				if game.combat.fleet.holds.held(unit):
					held += 1.0 / hz
				if unit.phase == unit.Phase.LIVE and was == unit.Phase.WARN and off < 0.0 and unit.telegraph() != null:
					var gap: Vector3 = game.player.ball_position() - unit.telegraph().center
					off = Vector2(gap.x, gap.z).length()
				was = unit.phase
			if is_instance_valid(unit):
				print("past | %s | %.0f | %d | %s | %d | %.2f | %.0f" % [kind, speed, unit.warned, "%.1f" % off if off >= 0.0 else "-", unit.caught, held, hurt])


func _run() -> void:
	_holders_stand_nowhere()
	await _boot()
	await _through_the_middle()
	if T.plays("table", false):
		await _rolling_past()
	await _clear()
	game.free()
	SimClock.ticks = false
	quit(t.verdict())
