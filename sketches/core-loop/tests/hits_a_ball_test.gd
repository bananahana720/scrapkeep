# smoke: solo timeout=900s fixed-fps=90
extends SceneTree

# A pack hits a ball that rolls on, and misses one that reads the warning. tools/hit_table.gd prints the whole table.
# - Steady: straight past or round a circle, at 20 m/s. Rolling on is no way out, at 60, 90 and 120 ticks a second.
# - By hand: it turns, rolls straight and turns again, at 14 and 20 m/s. It is not safe from anybody but the lobber,
#   whose shell flies for 1.9 s: few turns last that long.
# - Answered: it sees the mark and holds a side key, brakes, boosts or jumps, as a player would. Then it is safe.
#   Only turning towards the machine is no answer.
# A ball that rides up a flipper's plate has met it, but is not hit.
# The harpoon rig and the magnet lose to a ball that rolls: it takes them, or their pile, along unharmed. They hit
# one that crawls or stands. One that crawls and answers the magnet's ring gets away.
# --only=chaser (or another machine) runs one machine, --part=steady, hand, answered, rolling or slow one part.
# PLANT --plant-blind-to-turns -> [chaser: round a circle]
# PLANT --plant-marks-follow -> [chaser: a ball that turns away is safe]
# PLANT --plant-blind-to-speed -> [chaser: a ball that boosts is safe]
# PLANT --plant-lets-fast-off -> [chaser: as fast as a boosted ball, but all the time, is no way out]
# PLANT --plant-mark-stays -> [chaser: no red lies where a lunge cannot hit any more]
# PLANT --plant-magnet-aims-short -> [mag_trapper: a ball that crawls is hit]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const Rig := preload("res://tools/support/hit_rig.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# Shares in percent: steady and by hand of the blows that fell, answered of all marks, because a machine that the ball
# rams in its own attack has lost.
const STEADY := 75.0
const HAND := Vector2(40.0, 100.0)
const LOBBER := Vector2(0.0, 15.0)
const ANSWERED := 15.0
# How long red may stay once a lunge can only miss.
const RED_AFTER_S := 0.15
const HAND_ROLLS := 2
const ANSWER_ROLLS := 2
# What a boost makes of 14 m/s by the time the blow falls.
const BOOSTED := 21.0

var _t := T.new("hits_a_ball_test")
var _begun := 0


func _initialize() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = Game.YARD_TABLE
	root.add_child(game)
	_run(game)


func _run(game) -> void:
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_chaser")
	game.player.source = Intent.Scripted.new()
	while yard.pack.is_empty():
		await physics_frame
	var rig := Rig.new(game)
	rig.blind_to_turns = T.plant_active("--plant-blind-to-turns")
	rig.marks_follow = T.plant_active("--plant-marks-follow")
	rig.blind_to_speed = T.plant_active("--plant-blind-to-speed")
	rig.lets_fast_off = T.plant_active("--plant-lets-fast-off")
	rig.marks_stay = T.plant_active("--plant-mark-stays")
	rig.magnet_aims_short = T.plant_active("--plant-magnet-aims-short")
	var ended := 0
	for kind in Rig.KINDS:
		if not _asked("--only=", kind):
			continue
		for part in (["rolling", "slow"] if Rig.KINDS[kind].has("won_by") else ["steady", "hand", "answered"]):
			if _asked("--part=", part):
				_begun += 1
				await call("_" + part, rig, kind)
				ended += 1
	_t.check("every part ran to its end", _begun > 0 and ended == _begun, "%d of %d" % [ended, _begun])
	quit(_t.verdict())


func _asked(flag: String, what: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(flag):
			return arg.trim_prefix(flag) == what
	return true


func _steady(rig, kind: String) -> void:
	var before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for path in ["past", "turn"]:
			var sum := Rig.count(await rig.roll(kind, path, 20.0))
			_t.check("%s: %s at %d Hz, rolling on is no way out" % [kind, "round a circle" if path == "turn" else "straight past", hz],
				sum.fell >= 2 and _met(sum) >= STEADY, _told(sum))
	Engine.physics_ticks_per_second = before
	if kind == "chaser":
		var blows := []
		for i in ANSWER_ROLLS:
			blows.append_array(await rig.roll(kind, "past", BOOSTED))
		var sum := Rig.count(blows)
		_t.check("chaser: as fast as a boosted ball, but all the time, is no way out", sum.fell >= 3 and _met(sum) >= STEADY, _told(sum))


func _hand(rig, kind: String) -> void:
	var want: Vector2 = LOBBER if kind == "lobber" else HAND
	var blows := []
	for pace in [14.0, 20.0]:
		for i in HAND_ROLLS:
			blows.append_array(await rig.roll(kind, "hand", pace))
	var sum := Rig.count(blows)
	_t.check("%s: steered by hand, between %.0f and %.0f in 100 find it" % [kind, want.x, want.y],
		sum.fell >= 6 and _met(sum) >= want.x and _met(sum) <= want.y, _told(sum))


func _answered(rig, kind: String) -> void:
	for answer in Rig.ANSWERS:
		var blows := []
		for pace in [14.0, 20.0]:
			for i in ANSWER_ROLLS:
				blows.append_array(await rig.roll(kind, "past", pace, answer))
		if answer == "turns":
			blows = blows.filter(func(blow): return not blow.toward)
		var sum := Rig.count(blows)
		_t.check("%s: a ball that %s is safe" % [kind, "turns away" if answer == "turns" else answer],
			sum.marks >= 4 and 100.0 * sum.landed / sum.marks <= ANSWERED, _told(sum))
		if kind == "chaser" and answer == "boosts":
			_t.check("chaser: no red lies where a lunge cannot hit any more",
				rig.took.get("called_off", 0) >= 4 and rig.took.get("red_after_s", 0.0) <= RED_AFTER_S,
				"%d lunges called off, red seen for %.2f s at most after that" % [rig.took.get("called_off", 0), rig.took.get("red_after_s", 0.0)])
	if kind == "chaser":
		_t.check("chaser: a lunge that can hit shows its red", rig.took.get("unseen", 0) == 0, "%d ticks without it" % rig.took.get("unseen", 0))


func _rolling(rig, kind: String) -> void:
	for answer in ["", "boosts"]:
		var blows := []
		for pace in [14.0, 20.0]:
			for path in (["past", "turn"] if answer == "" else ["past"]):
				blows.append_array(await rig.roll(kind, path, pace, answer))
		var sum := Rig.count(blows)
		_t.check("%s: a ball that %s is never hurt, and takes some along" % [kind, "boosts" if answer != "" else "rolls on"],
			sum.marks >= 4 and sum.landed == 0 and sum.rode > 0, _told(sum))


func _slow(rig, kind: String) -> void:
	for pace in [3.0, 0.0]:
		var straight := []
		for i in (2 if kind == "mag_trapper" else 1):
			straight.append_array(await rig.roll(kind, "crawl", pace))
		var sum := Rig.count(straight)
		_t.check("%s: a ball that %s is hit" % [kind, "stands" if pace == 0.0 else "crawls"], sum.fell >= (4 if kind == "mag_trapper" else 2) and _met(sum) >= STEADY, _told(sum))
	if kind == "mag_trapper":
		for answer in ["turns", "boosts"]:
			var blows := []
			for i in 2 * ANSWER_ROLLS:
				blows.append_array(await rig.roll(kind, "crawl", 3.0, answer))
			var sum := Rig.count(blows)
			_t.check("%s: a ball that crawls and then %s gets away" % [kind, answer], sum.marks >= 4 and sum.landed <= 0.25 * sum.marks, _told(sum))


# Hits and rides up the plate, of the blows that fell.
static func _met(sum: Dictionary) -> float:
	return 100.0 * (sum.landed + sum.rode) / maxf(1.0, sum.fell)


static func _told(sum: Dictionary) -> String:
	return "%d of %d found it, %d rode it or took it along, %d broken off, misses %.1f m and %+.2f s" % [sum.landed, sum.fell, sum.rode, sum.broken,
		sum.outside, sum.seconds]
