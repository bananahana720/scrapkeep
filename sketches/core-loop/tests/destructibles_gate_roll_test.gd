# smoke: solo timeout=300s
extends SceneTree

# A gate on the line does not stop the ball. A gate is an `on_line` destructible row above tier 1 (a `group` of them
# is one gate; destructibles_world1_test.gd excuses it the loose-cover rules for this promise), or an `on_line`
# shortcut of any tier. Each gate is rolled
# in the booted game at 15 and 25 m/s by a Class I ball with no input, straight through each long face, down the
# middle of the run it stands across: the ball gets past (over, under or through) and keeps KEEP of the speed it
# arrived with. A shortcut is there to be smashed through: its pieces fly and the ball keeps KEEP_SHORTCUT.
# Planted: a solid wall where the gate stands fails, and so does the shortcut one tier up.
#
# Output: one `GATE <park> <gate> <speed> <face> ...` line per roll.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const DW := preload("res://tests/destructibles_world1_test.gd")

const STAGE := 2
const MAP := "park_flume"
const SPEEDS := [15.0, 25.0]
const KEEP := 0.7
const KEEP_SHORTCUT := 0.9
# The roll starts START_M short of the gate's middle; speed is read NEAR_M before it and NEAR_M past it.
const START_M := 14.0
const NEAR_M := 6.0
const MAX_S := 4.0
const HZ := 90

var t := T.new("destructibles_gate_roll_test")
var game


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.run.run_seed_override = 1
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	Engine.physics_ticks_per_second = HZ
	await _fresh_stage()
	var gates := gates_of(DW.world(MAP)["park"].get("destructible_rows", []))
	t.check("%s has gates to roll" % MAP, not gates.is_empty(), str(gates.keys()))
	for gate: String in gates:
		var rows: Array = gates[gate]
		for speed: float in SPEEDS:
			for face: float in [1.0, -1.0]:
				await _fresh_stage()
				var roll := await _roll(rows, speed, face)
				print("GATE %s %s %.0f face %+.0f arrived %.1f left %.1f kept %.0f%% past %s broke %d of %d" % [MAP, gate, speed, face,
					roll["in"], roll["out"], 100.0 * roll["kept"], roll["past"], roll["broke"], rows.size()])
				t.check("%s %s at %.0f, face %+.0f: the ball gets past with %.0f%% of its speed" % [MAP, gate, speed, face, keep_of(rows) * 100.0],
					passes(roll, rows), "past %s kept %.0f%% broke %d" % [roll["past"], 100.0 * roll["kept"], roll["broke"]])
	await _planted(gates.values()[0])
	for gate: String in gates:
		if is_shortcut(gates[gate]):
			await _planted_heavy(gates[gate])
	game.free()
	quit(t.verdict())


static func gates_of(rows: Array) -> Dictionary:
	var out := {}
	for row: Dictionary in rows:
		if row.has("on_line") and (int(row["tier"]) > 1 or bool(row.get("shortcut", false))):
			out.get_or_add(String(row.get("group", row["id"])), []).append(row)
	return out


static func is_shortcut(rows: Array) -> bool:
	return rows.any(func(row: Dictionary) -> bool: return bool(row.get("shortcut", false)))


static func keep_of(rows: Array) -> float:
	return KEEP_SHORTCUT if is_shortcut(rows) else KEEP


static func passes(roll: Dictionary, rows: Array) -> bool:
	return roll["past"] and roll["kept"] >= keep_of(rows) and (roll["broke"] > 0 or not is_shortcut(rows))


# The stage as entered, its pieces whole.
func _fresh_stage() -> void:
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	var waited := 0
	while waited < 3000 and not (terrain.rows_ready(STAGE) and terrain.is_ready(STAGE) and game.flow.state_name() == "stage"):
		await process_frame
		waited += 1
	await _settle()


# The stage's breakables whole and built.
func _settle() -> void:
	var waited := 0
	var pieces = game.ctx.destructibles
	while waited < 3000 and not pieces.is_built():
		await process_frame
		waited += 1
	for i in 40:
		await physics_frame


# Straight through the gate's long face (its rows' local z), `face` choosing the side it starts on.
func _roll(rows: Array, speed: float, face: float) -> Dictionary:
	var first: Dictionary = rows[0]
	var mid := Vector2.ZERO
	for row: Dictionary in rows:
		mid += Vector2(float(row["at"][0]), float(row["at"][2]))
	mid /= rows.size()
	var yaw := deg_to_rad(float(first.get("yaw_deg", 0.0)))
	var dir := Vector2(sin(yaw), cos(yaw)) * face
	var start := mid - dir * START_M
	var player = game.player
	var at: Vector3 = game.ctx.terrain.drop_point(start.x, start.y, player.tuning.RADIUS + 0.05)
	var before: int = game.ctx.destructibles.intact_count()
	player.source.hold.move = Vector2.ZERO
	player.reset_to(at, Vector3(dir.x, 0.0, dir.y) * speed)
	var roll := {"in": 0.0, "out": 0.0, "kept": 0.0, "past": false, "broke": 0}
	# The arrival speed stops counting once the ball has reached the gate, so a bounce back cannot rewrite it.
	var arrived := false
	for tick in int(HZ * MAX_S):
		await physics_frame
		var p: Vector3 = player.shown_position()
		var v: Vector3 = player.state.velocity
		var along := (Vector2(p.x, p.z) - mid).dot(dir)
		var spd := Vector2(v.x, v.z).length()
		arrived = arrived or (along > -NEAR_M and roll["in"] > 0.0)
		if not arrived:
			roll["in"] = spd
		if along >= NEAR_M:
			roll["out"] = spd
			roll["past"] = true
			break
	roll["kept"] = roll["out"] / maxf(roll["in"], 0.1)
	roll["broke"] = before - int(game.ctx.destructibles.intact_count())
	return roll


# A solid wall where the first gate stands, wider than it and taller than a ball can jump.
func _planted(rows: Array) -> void:
	await _fresh_stage()
	var first: Dictionary = rows[0]
	var shape := BoxShape3D.new()
	shape.size = Vector3(float(first["size"][0]) + 10.0, 30.0, 1.0)
	var box := CollisionShape3D.new()
	box.shape = shape
	var wall := StaticBody3D.new()
	wall.add_child(box)
	wall.position = Vector3(float(first["at"][0]), game.ctx.terrain.height(float(first["at"][0]), float(first["at"][2])), float(first["at"][2]))
	wall.rotation.y = deg_to_rad(float(first.get("yaw_deg", 0.0)))
	root.add_child(wall)
	var roll := await _roll(rows, SPEEDS[0], 1.0)
	t.check("planted: a solid wall where the gate stands fails", not passes(roll, rows), "past %s kept %.0f%%" % [roll["past"], 100.0 * roll["kept"]])
	wall.free()


# The shortcut a tier up, which a Class I ball cannot break: it must fail.
func _planted_heavy(rows: Array) -> void:
	await _fresh_stage()
	var id := String(rows[0]["id"])
	var live: Array = game.ctx.terrain.map().park["destructible_rows"]
	var row: Dictionary = live.filter(func(r: Dictionary) -> bool: return String(r["id"]) == id)[0]
	var tier: int = row["tier"]
	row["tier"] = tier + 1
	game.world.rebuild_destructibles()
	await _settle()
	var roll := await _roll(rows, SPEEDS[0], 1.0)
	print("GATE %s planted %s tier %d past %s kept %.0f%% broke %d" % [MAP, id, tier + 1, roll["past"], 100.0 * roll["kept"], roll["broke"]])
	t.check("planted: %s at tier %d stops the ball" % [id, tier + 1], not passes(roll, rows), "past %s kept %.0f%%" % [roll["past"], 100.0 * roll["kept"]])
	row["tier"] = tier
