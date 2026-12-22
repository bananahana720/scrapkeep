extends SceneTree

# A direction key held on a wall mount rolls the ball off it, with the speed it came with.
# PLANT --plant-stuck-mount -> [W held through a mount at full speed lets go in time]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")

const RATES := [60, 90, 120]
const SPACING := 60.0
const WATCH_S := 1.0
const W := Vector2(0, 1)
const A := Vector2(-1, 0)
const S := Vector2(0, -1)
const D := Vector2(1, 0)
# The wall stands at -Z before the ball, and the view looks straight at it. `from` is the speed at the
# mount, `keys` are down from before it, `later` go down 0.3 s after it.
const CASES := {
	"rush": {"from": Vector3(0, 0, -20), "keys": W},
	"slant": {"from": Vector3(-12, 0, -16), "keys": W},
	"boxed": {"from": Vector3(0, 0, -20), "keys": W, "block": true},
	"glance": {"from": Vector3(-24, 0, -7), "keys": W},
	"glance back": {"from": Vector3(-24, 0, -7), "later": D},
	"square": {"from": Vector3(0, 0, -35), "keys": W},
	"slow": {"from": Vector3(0, 0, -3), "keys": W},
	"right": {"from": Vector3(0, 0, -20), "later": D},
	"left": {"from": Vector3(0, 0, -20), "later": A},
	"back": {"from": Vector3(0, 0, -20), "later": S},
	"corner": {"from": Vector3(0, 0, -20), "later": Vector2(1, 1)},
	"none": {"from": Vector3(0, 0, -20)},
	"charging": {"from": Vector3(0, 0, -20), "keys": W, "jump": true},
	"let go": {"from": Vector3(0, 0, -20), "keys": W, "drop": true},
	"outpost": {"from": Vector3(0, 0, -20), "keys": W, "outpost": true},
}

var t := T.new("mount_roll_off_test")
var _rate := -1
var _tick := 0
var _balls := []
var _done := {}


func _initialize() -> void:
	for i in CASES.size():
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(50, 60, 2)
		wall.add_child(shape)
		wall.position = Vector3(SPACING * i, 100, -4)
		root.add_child(wall)
		if CASES.values()[i].has("block"):
			var block := wall.duplicate()
			block.position = wall.position + Vector3(31, 0, 4)
			root.add_child(block)


func _ball(name: String, lane: int) -> void:
	var case: Dictionary = CASES[name]
	var world := Node3D.new()
	root.add_child(world)
	var events := GameEvents.new()
	world.add_child(events)
	var player := PlayerBall.new()
	world.add_child(player)
	var from := Vector3(SPACING * lane, 105, -1.5)
	player.setup(Tuning.new(), events, from)
	var source := Intent.Scripted.new()
	source.hold = {"move": case.get("keys", Vector2.ZERO)}
	player.source = source
	player.reset_to(from, case["from"])
	var ball := {"name": name, "case": case, "player": player, "source": source, "world": world, "on": -1, "off": -1, "v": Vector3.ZERO, "said": []}
	events.dismounted.connect(func(v: Vector3): ball["said"].append(v))
	_balls.append(ball)


func _physics_process(_delta: float) -> bool:
	if _balls.is_empty():
		_rate += 1
		if _rate >= RATES.size():
			_judge()
			quit(t.verdict())
			return true
		Engine.physics_ticks_per_second = RATES[_rate]
		_tick = 0
		var lane := 0
		for name: String in CASES:
			_ball(name, lane)
			lane += 1
		return false
	_tick += 1
	var hz: int = RATES[_rate]
	for ball in _balls:
		_step(ball, hz)
	if _tick < roundi(WATCH_S * hz) + 8:
		return false
	var seen := {}
	for ball in _balls:
		seen[ball["name"]] = ball
		ball["world"].queue_free()
	_balls.clear()
	_done[hz] = seen
	return false


func _step(ball: Dictionary, hz: int) -> void:
	var kit = ball["player"].kit
	var case: Dictionary = ball["case"]
	var held: Dictionary = ball["source"].hold
	if _tick == 1:
		ball["source"].press = {"mount_pressed": true}
	if kit.mounted and ball["on"] < 0:
		ball["on"] = _tick
		if case.has("outpost"):
			Augments.mount_outpost(kit, ball["player"].state, kit.mount_face, kit.mount_normal, 20.0)
		if case.has("jump"):
			ball["source"].press = {"jump_pressed": true}
			held["jump_held"] = true
	if ball["on"] < 0:
		return
	if T.plant_active("--plant-stuck-mount"):
		kit.mount_rolls = false
	var since: float = float(_tick - ball["on"]) / hz
	if case.has("drop"):
		held["move"] = Vector2.ZERO if since > 0.05 and since < 0.1 else W
	if case.has("later") and since >= 0.3:
		held["move"] = case["later"]
	if not kit.mounted and ball["off"] < 0:
		ball["off"] = _tick
		ball["v"] = ball["player"].state.velocity


func _judge() -> void:
	var cruise: float = Tuning.new().f("cruise")
	for hz: int in RATES:
		var seen: Dictionary = _done[hz]
		var rate := "%d Hz: " % hz
		var on := 0
		for name: String in CASES:
			on += int(seen[name]["on"] > 0)
		t.check("every ball got on its wall", on == CASES.size(), rate + "%d of %d" % [on, CASES.size()])
		var rush := _off(seen, "rush", hz)
		t.check("W held through a mount at full speed lets go in time", rush["s"] > 0.0 and rush["s"] <= 0.6 and rush["speed"] >= 8.0, rate + rush["text"])
		t.check("but not at once", rush["s"] >= 0.45, rate + rush["text"])
		t.check("it keeps the speed it came with, up to cruise", absf(rush["speed"] - cruise) < 0.6, rate + rush["text"])
		var glance := _off(seen, "glance", hz)
		t.check("a glancing ball keeps its speed along the wall", glance["v"].x <= -24.0 * 0.9, rate + glance["text"])
		var turned := _off(seen, "glance back", hz)
		t.check("but not the other way", turned["v"].x > 0.0 and absf(turned["speed"] - cruise) < 0.6, rate + turned["text"])
		var square := _off(seen, "square", hz)
		t.check("a square hit gives no more than cruise sideways", absf(square["speed"] - cruise) < 0.6, rate + square["text"])
		var slow := _off(seen, "slow", hz)
		t.check("a slow ball still rolls off", absf(slow["speed"] - 8.0) < 0.6, rate + slow["text"])
		var slant := _off(seen, "slant", hz)
		t.check("straight into the wall it goes on the way it came", slant["v"].x < -7.0 and absf(slant["v"].z) < 1.0, rate + slant["text"])
		var boxed := _off(seen, "boxed", hz)
		t.check("square into the wall it takes the side with room", rush["v"].x > 7.0 and boxed["v"].x < -7.0, rate + "open %s, blocked right %s" % [rush["text"], boxed["text"]])
		for way: Array in [["right", Vector3.RIGHT], ["left", Vector3.LEFT], ["back", Vector3.BACK], ["corner", Vector3.RIGHT]]:
			var off := _off(seen, way[0], hz)
			t.check("a key pressed on the wall rolls that way, or along the wall", off["s"] > 0.5 and off["s"] < 0.62
				and off["v"].normalized().dot(way[1]) > 0.95, rate + String(way[0]) + " " + off["text"])
		var dropped := _off(seen, "let go", hz)
		t.check("a key let go once counts from the next press", dropped["s"] > 0.3 and dropped["s"] < 0.42, rate + dropped["text"])
		for name: String in ["none", "charging", "outpost"]:
			t.check("no key, a charging slingshot and an outpost keep the ball on", seen[name]["off"] < 0, rate + name)
		t.check("rolling off is no slingshot", seen["rush"]["said"] == [Vector3.ZERO], rate + str(seen["rush"]["said"]))


func _off(seen: Dictionary, name: String, hz: int) -> Dictionary:
	var ball: Dictionary = seen[name]
	var v: Vector3 = ball["v"]
	var s: float = float(ball["off"] - ball["on"]) / hz if ball["off"] > 0 else -1.0
	return {"s": s, "v": v, "speed": Vector2(v.x, v.z).length(), "text": "off after %.2f s with %.1v" % [s, v]}
