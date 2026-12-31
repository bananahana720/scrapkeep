extends SceneTree
# guards: src/movement/augments.gd _ground_ahead _rolls_off _keys _mount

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
const WATCH_S := 3.0
const LEAN := 0.45
const CLIMB := 0.7
const W := Vector2(0, 1)
const A := Vector2(-1, 0)
const S := Vector2(0, -1)
const D := Vector2(1, 0)
# The wall stands at -Z before the ball, and the view looks straight at it. `from` is the speed at the
# mount, `keys` are down from before it, `later` go down 0.3 s after it. `hold` is held from the mount on,
# `until` a time. Ground lies 6 m below the ball, but not in a lane with `deep`. A `lean` wall tips away.
# `climb` is ground that rises to the right from close below the ball, `near` a second wall close on the right.
# `stick` gives the angles off straight ahead: at the mount, from 0.3 s and from 0.6 s.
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
	"winch": {"from": Vector3(0, 0, -20), "keys": W, "winch": true, "hold": ["harpoon_held", "winch_held"]},
	"winch done": {"from": Vector3(0, 0, -20), "keys": W, "winch": true, "hold": ["harpoon_held", "winch_held"], "until": 1.0},
	"fire": {"from": Vector3(0, 0, -20), "keys": W, "hold": ["fire_held"]},
	"special": {"from": Vector3(0, 0, -20), "keys": W, "hold": ["special_held"]},
	"fire done": {"from": Vector3(0, 0, -20), "keys": W, "hold": ["fire_held"], "until": 1.0},
	"fire, new key": {"from": Vector3(0, 0, -20), "later": W, "hold": ["fire_held"]},
	"fire, second key": {"from": Vector3(0, 0, -20), "keys": W, "later": Vector2(1, 1), "hold": ["fire_held"]},
	"deep": {"from": Vector3(0, 0, -20), "keys": W, "deep": true},
	"deep, new key": {"from": Vector3(0, 0, -20), "later": W, "deep": true},
	"lean": {"from": Vector3(0, 0, -20), "keys": W, "lean": true},
	"deep lean": {"from": Vector3(0, 0, -20), "keys": W, "lean": true, "deep": true},
	"deep wall": {"from": Vector3(12, 0, -16), "keys": W, "near": true, "deep": true},
	"near wall": {"from": Vector3(12, 0, -16), "keys": W, "near": true},
	"climb": {"from": Vector3(12, 10, -16), "keys": W, "climb": true, "deep": true},
	"stick drifts": {"from": Vector3(0, 0, -20), "stick": [27, 32, 32], "hold": ["fire_held"]},
	"stick dips": {"from": Vector3(0, 0, -20), "stick": [45, 28, 45], "hold": ["fire_held"]},
	"stick turns": {"from": Vector3(0, 0, -20), "stick": [0, 60, 60], "hold": ["fire_held"]},
}

var t := T.new("mount_roll_off_test")
var _rate := -1
var _tick := 0
var _balls := []
var _done := {}


func _initialize() -> void:
	for i in CASES.size():
		var case: Dictionary = CASES.values()[i]
		var wall := _box(Vector3(50, 60, 2), Vector3(SPACING * i, 100, -4))
		if case.has("lean"):
			wall.basis = Basis(Vector3.RIGHT, -LEAN)
			wall.position = Vector3(SPACING * i, 105, -3) - wall.basis.z
		if case.has("block"):
			_box(Vector3(50, 60, 2), wall.position + Vector3(31, 0, 4))
		if case.has("near"):
			_box(Vector3(50, 60, 2), wall.position + Vector3(27.5, 0, 4))
		if case.has("climb"):
			# A skin like the real ground: a look down from under it finds nothing.
			var skin := ConcavePolygonShape3D.new()
			skin.backface_collision = true
			skin.set_faces(PackedVector3Array([Vector3(-20, 0, -15), Vector3(20, 0, -15), Vector3(20, 0, 15),
				Vector3(-20, 0, -15), Vector3(20, 0, 15), Vector3(-20, 0, 15)]))
			var slope := _box(Vector3.ONE, Vector3(SPACING * i, 103.6, 12))
			slope.basis = Basis(Vector3.BACK, CLIMB)
			(slope.get_child(0) as CollisionShape3D).shape = skin
		if not case.has("deep"):
			_box(Vector3(50, 2, 30), Vector3(SPACING * i, 98, 12))


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	root.add_child(body)
	return body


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
	source.hold = {"move": _stick(case["stick"][0]) if case.has("stick") else case.get("keys", Vector2.ZERO)}
	player.source = source
	player.reset_to(from, case["from"])
	if case.has("winch"):
		player.tree.reset("pylon_engineer")
		for pick: String in ["s_beachhead", "s_bulwark", "s_rope_anchor"]:
			player.tree.open_checkpoint()
			player.tree.pick(pick)
		player.grapple_to(Vector3(from.x, from.y, -3), Vector3.BACK)
		for key: String in case["hold"]:
			source.hold[key] = true
	var ball := {"name": name, "case": case, "player": player, "source": source, "world": world, "on": -1, "off": -1, "mounts": 0, "was": false, "v": Vector3.ZERO, "said": []}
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
	if _tick == 1 and not case.has("winch"):
		ball["source"].press = {"mount_pressed": true}
	ball["mounts"] += int(kit.mounted and not ball["was"])
	ball["was"] = kit.mounted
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
	for key: String in case.get("hold", []):
		held[key] = since < case.get("until", INF)
	if case.has("later") and since >= 0.3:
		held["move"] = case["later"]
	if case.has("stick"):
		held["move"] = _stick(case["stick"][mini(floori(since / 0.3 + 0.001), 2)])
	if not kit.mounted and ball["off"] < 0:
		ball["off"] = _tick
		ball["v"] = ball["player"].state.velocity


func _stick(degrees: float) -> Vector2:
	return Vector2.DOWN.rotated(-deg_to_rad(degrees))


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
		for name: String in ["none", "outpost"]:
			t.check("no key and an outpost keep the ball on", seen[name]["off"] < 0, rate + name)
		# A full slingshot fires by itself in the end.
		var charging := _off(seen, "charging", hz)
		t.check("a charging slingshot keeps the ball on until it fires", (charging["s"] < 0.0 or charging["s"] > 1.0)
			and not seen["charging"]["said"].has(Vector3.ZERO), rate + charging["text"])
		t.check("a held winch keeps the ball on, and it gets on once", seen["winch"]["off"] < 0 and seen["winch"]["mounts"] == 1,
			rate + "%d mounts, %s" % [seen["winch"]["mounts"], _off(seen, "winch", hz)["text"]])
		for name: String in ["fire", "special", "deep", "deep lean", "deep wall", "stick drifts", "stick dips"]:
			t.check("an old key does not count while shooting or over a drop", seen[name]["off"] < 0, rate + name + " " + _off(seen, name, hz)["text"])
		for name: String in ["fire, new key", "fire, second key", "deep, new key", "stick turns"]:
			var off := _off(seen, name, hz)
			t.check("a new key counts while shooting and over a drop", off["s"] > 0.5 and off["s"] < 0.62, rate + name + " " + off["text"])
		for name: String in ["winch done", "fire done"]:
			var off := _off(seen, name, hz)
			t.check("the old key counts again once the winch or the fire is let go", off["s"] > 1.2 and off["s"] < 1.32, rate + name + " " + off["text"])
		for name: String in ["climb", "near wall"]:
			var off := _off(seen, name, hz)
			t.check("climbing ground and a wall close by are no drop", off["s"] > 0.0 and off["s"] <= 0.6, rate + name + " " + off["text"])
		var lean := _off(seen, "lean", hz)
		t.check("off a leaning wall it goes level and along the wall", lean["s"] > 0.0 and lean["s"] <= 0.6 and absf(lean["v"].normalized().x) > 0.98, rate + lean["text"])
		t.check("rolling off is no slingshot", seen["rush"]["said"] == [Vector3.ZERO], rate + str(seen["rush"]["said"]))


func _off(seen: Dictionary, name: String, hz: int) -> Dictionary:
	var ball: Dictionary = seen[name]
	var v: Vector3 = ball["v"]
	var s: float = float(ball["off"] - ball["on"]) / hz if ball["off"] > 0 else -1.0
	return {"s": s, "v": v, "speed": Vector2(v.x, v.z).length(), "text": "off after %.2f s with %.1v" % [s, v]}
