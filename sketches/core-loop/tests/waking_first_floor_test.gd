extends SceneTree

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-mute-bar -> [every cracked plate moves the bar]
# PLANT --plant-one-plate -> [it takes two different plates]
# PLANT --plant-full-bar -> [only opening the floor finishes the piece]
# PLANT --plant-all-lit -> [only the plate that can go is lit]
# PLANT --plant-no-warning -> [a blow marked behind the lens is shown at the edge, one in the picture is not]

# What the first floor of the Waking tells the player. The bar answers every blow that does something,
# the words and the help name the cracked plate, only the plate that can go wears the colour of open,
# and a blow marked outside of the picture is shown at its edge.
# Evidence limit: values the picture is drawn from, not pixels.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const T := preload("res://tests/support/t.gd")

# The least step of the bar the eye finds, as a share of the piece.
const STEP := 0.03

var t := T.new("waking_first_floor_test")
var game
var boss
var f: Floors


func _initialize() -> void:
	_bar()
	_run.call_deferred()


func _bar() -> void:
	var floors := Floors.new()
	floors.age = 10.0
	var shares: Array[float] = [floors.floor_share()]
	for i in Floors.LEAVES:
		floors.lockout = 0.0
		floors.strike(Floors.spoke(i) * Floors.RING, true, 0.0)
		shares.append(0.5 if T.plant_active("--plant-mute-bar") else floors.floor_share())
	var cracked: float = shares.back()
	_strike(floors, 0)
	var broken := floors.floor_share()
	floors.hump = Vector3.RIGHT * 100.0
	for i in range(1, Floors.LEAVES):
		floors.call_machine(Floors.spoke(i) * Floors.RING)
		shares.append(0.5 if T.plant_active("--plant-mute-bar") else floors.floor_share())
	if T.plant_active("--plant-full-bar"):
		shares.append(1.0)
	print("bar: ", " ".join(shares.map(func(s): return "%.2f" % s)))
	t.check("every cracked plate moves the bar", range(1, 1 + Floors.LEAVES).all(func(i): return shares[i] >= shares[i - 1] + STEP), str(shares))
	t.check("a blow that comes too early moves it as well", shares[Floors.LEAVES + 1] > broken, str(shares))
	t.check("a plate that breaks moves it more than any crack", broken - cracked > 0.3 and shares[1] < 0.2, "%.2f to %.2f" % [cracked, broken])
	t.check("every step is drawn as a shorter piece", range(1, shares.size()).all(func(i): return _drawn(shares[i]) < _drawn(shares[i - 1]) - 0.5), str(shares.map(_drawn)))
	t.check("only opening the floor finishes the piece", shares.max() < 0.995, str(shares.max()))
	var again := floors.floor_share()
	floors.call_machine(Floors.spoke(1) * Floors.RING)
	t.near("the same early blow twice counts once", floors.floor_share(), again, 0.0001)
	# One plate is cracked and broken open. The floor goes at another one, never at the first.
	var short := Floors.new()
	short.age = 10.0
	short.landed = 0.0
	short.hump = short.target(0)
	for blow in 5:
		_strike(short, 0)
	if T.plant_active("--plant-one-plate"):
		short.opening = 0
	t.check("it takes two different plates", short.opening < 0 and short.leaves[0] == Floors.TORN and not short.ready(0), "opening %d" % short.opening)
	t.eq("the help goes on to another plate", short.next_leaf() != 0 and short.next_leaf() >= 0, true)
	short.hump = short.target(1)
	_strike(short, 1)
	_strike(short, 1)
	t.check("the second one takes the floor", short.opening == 1 and short.floor_share() == 1.0)


func _strike(floors: Floors, i: int) -> void:
	floors.lockout = 0.0
	floors.last_struck = -1
	floors.strike(Floors.spoke(i) * Floors.RING, true, 0.0)


# How long the piece of the bar is drawn, in pixels of its 51.
static func _drawn(share: float) -> float:
	return BossPlate.rest_of(Rect2(0, 0, 51, 14), minf(share, 0.99))[1].x


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	f = boss.floors
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	await _ticks(200)
	await _words()
	await _lit()
	await _edge()
	game.free()
	quit(t.verdict())


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _words() -> void:
	t.eq("the first job", boss.goal_words(), "Crack a floor plate")
	f.leaves[2] = Floors.TORN
	f.leaves[4] = Floors.CRACK
	f.strikes[4] = Floors.spoke(4) * Floors.RING
	f.ball_at = Floors.spoke(1) * Floors.RING
	t.eq("the job once a plate is cracked", boss.goal_words(), "Slam the cracked plate")
	f.guide_leaf = -1
	await _ticks(2)
	t.eq("the plate above the bar says it too", boss.warden.get_meta("plate_name"), "Slam the cracked plate")
	t.check("the help goes to the cracked plate, however far", f.guide_at().is_equal_approx(f.target(4)) and f.next_leaf() == 4)
	f.leaves[4] = Floors.WHOLE
	t.eq("with one plate broken and none cracked the job is to crack one", boss.goal_words(), "Crack a floor plate")
	f.leaves[4] = Floors.CRACK


func _lit() -> void:
	f.next_attack = f.age + 1000.0
	f.landed = 0.0
	game.player.reset_to(boss.arena_center() + Vector3.UP * (f.floor_height(1) + 1.0) + f.target(4), Vector3.ZERO)
	for i in 240:
		f.hump = f.target(4)
		await physics_frame
	var rows: Array = boss.find_children("*", "Node3D", true, false).filter(func(n): return "leaves" in n)[0].leaves[1]
	var open: Array = rows.map(func(row): return float(row.skin.get_shader_parameter("open")) > 0.0)
	if T.plant_active("--plant-all-lit"):
		open.fill(true)
	t.check("only the plate that can go is lit", open.find(true) == 4 and open.count(true) == 1, str(open))
	t.check("the cracked plate hangs through and lets light in", rows[4].skin.get_shader_parameter("sag") > 0.2 and rows[4].skin.get_shader_parameter("lit") > 0.9
		and not rows[1].skin.get_shader_parameter("lit") > 0.0)


# A bite is marked while the player looks away from it, then the look goes round once.
func _edge() -> void:
	f.leaves.fill(Floors.WHOLE)
	f.strikes.clear()
	game.player.reset_to(boss.arena_center() + Vector3.UP * (f.floor_height(1) + 1.0), Vector3.ZERO)
	await _ticks(30)
	f.next_attack = 0.0
	for i in 200:
		await physics_frame
		if boss.blow() != null:
			break
	boss.set_physics_process(false)
	var mark = boss.blow()
	if mark == null:
		t.check("a bite is marked", false)
		return
	mark.centre = boss.arena_center() + Vector3.UP * f.floor_height(1) + Vector3.FORWARD * 24.0
	var to: Vector3 = (mark.centre - game.player.shown_position()) * Vector3(1, 0, 1)
	game.ctx.camera.snap(to.normalized())
	await _ticks(20)
	var ahead := _blows()
	game.ctx.camera.snap(-to.normalized())
	await _ticks(2)
	var behind := _blows()
	t.check("a blow marked behind the lens is shown at the edge, one in the picture is not", ahead == 0 and behind == 1, "%d and %d" % [ahead, behind])
	var changes := 0
	var last := behind
	for i in 360:
		game.ctx.camera.yaw += TAU / 360.0 + 0.006 * sin(i * 2.0)
		await physics_frame
		var now := _blows()
		changes += int(now != last)
		last = now
	t.check("a full turn switches it twice, no flicker", changes == 2, "%d changes" % changes)
	boss.set_physics_process(true)
	await _ticks(3 * Engine.physics_ticks_per_second)
	t.check("it goes with its blow", boss.blow() != null or _blows() == 0)


func _blows() -> int:
	if T.plant_active("--plant-no-warning"):
		return 0
	return game.hud.edge_markers.markers(root.get_visible_rect().size).filter(func(mark): return mark.get("head", "") == "blow").size()
