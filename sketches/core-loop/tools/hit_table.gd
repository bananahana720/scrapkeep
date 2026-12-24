extends SceneTree

# How often each machine's blow finds a ball that rolls on, and by how much it misses: metres, seconds, side.
# Use: godot --headless --fixed-fps 90 --path sketches/core-loop -s res://tools/hit_table.gd -- --yard=one_chaser --kinds=chaser
#   --kinds=a,b   chaser, lobber, ramp_flipper, plated_brute, hooker, mag_trapper (all)
#   --paces=14,20 metres per second (10, 14, 20, 28)
#   --paths=past,at,turn,hand   beside them, over them, round a circle through them, steered as by hand (all four)
#   --paths=crawl --paces=3     slowly past one pack for 20 s, no key held
#   --crew        one of the crew instead of a leader
#   --throws      lets the ball go for a second after each blow that lands: a "throw" line says where that took it (past, crawl)
#   --answers     the ball reads each warning instead and answers it with a player's keys (Rig.ANSWERS)
#   --rolls=3     this many rolls for each row (1)
#   --stage=4     that stage's rules (1). A "cost" line under each row says what the blows took from the ball there,
#                 with --tune=mobs.glance_share_by_stage=... for the share a ball at speed pays
#                 and how many ordinary blows took no health, little or a lot there
#   --hz=60       physics ticks a second (90)
#   --blows       one line for each blow as well
#
# A row counts blows whose mark appeared. "broken" never fell: the ball rammed its owner, or it was knocked off.
# A miss is measured where blow and ball came nearest: metres outside the mark, and how that place lay to the ball.
# "early" the blow fell ahead of the ball, "late" behind it. "in" and "out" are the sides of the turn.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const Rig := preload("res://tools/support/hit_rig.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const PATHS := ["past", "at", "turn", "hand"]
const PACES := [10.0, 14.0, 20.0, 28.0]


var _refused := 0


func _initialize() -> void:
	SimClock.ticks = true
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
	Engine.physics_ticks_per_second = int(_list("hz", [90])[0])
	var rig := Rig.new(game)
	rig.stage = int(_list("stage", [1])[0])
	rig.crew = "--crew" in OS.get_cmdline_user_args()
	rig.lets_fly = "--throws" in OS.get_cmdline_user_args()
	var kinds: Array = _list("kinds", Rig.KINDS.keys())
	var paces: Array = _list("paces", PACES).map(func(p): return float(p))
	print("hits | machine | ball | m/s | marks | broken | sent back | landed | lands % | misses: m outside (median) | s off (median) | early/late | in/out (left/right) | hurt | rode")
	for kind in kinds:
		if "--answers" in OS.get_cmdline_user_args():
			for answer in Rig.ANSWERS:
				for pace in paces:
					_say(kind, answer, pace, await _rolls(rig, kind, "past", pace, answer))
					_cost(kind, answer, pace, rig)
		else:
			for path in _list("paths", PATHS):
				for pace in paces:
					_say(kind, path, pace, await _rolls(rig, kind, path, pace))
					_cost(kind, path, pace, rig)
	if _refused > 0:
		print("cost | WORTHLESS: in %d ticks no blow could cost anything" % _refused)
	quit(1 if _refused > 0 else 0)


func _rolls(rig, kind: String, path: String, pace: float, answer := "") -> Array:
	var blows := []
	rig.took = {}
	rig.throws.clear()
	for i in int(_list("rolls", [1])[0]):
		blows.append_array(await rig.roll(kind, path, pace, answer))
	_refused += int(rig.took.get("refused", 0))
	return blows


func _list(name: String, all: Array) -> Array:
	var flag := "--%s=" % name
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(flag):
			return Array(arg.trim_prefix(flag).split(",", false))
	return all


func _say(kind: String, path: String, pace: float, blows: Array) -> void:
	var sum := Rig.count(blows)
	print("hits | %s | %s | %.0f | %d | %d | %d | %d | %s | %.1f | %+.2f | %d/%d | %d/%d | %d | %d" % [kind, path, pace, sum.marks, sum.broken,
		sum.back, sum.landed, "%.0f" % sum.share if sum.fell > 0 else "-", sum.outside, sum.seconds, sum.early, sum.late, sum.inner, sum.outer, sum.hurt, sum.rode])
	if "--blows" in OS.get_cmdline_user_args():
		for blow in blows:
			print("blow | %s | %s | %.0f | %s" % [kind, path, pace, Rig.line(blow)])


func _cost(kind: String, path: String, pace: float, rig) -> void:
	var health := float(rig.took.get("health", 0.0))
	print("cost | %s | %s | %.0f | stage %d | %d packs | %.0f s | %d paid | %.1f health | %.1f a minute | at speed: %d nothing, %d little, %d a lot" % [kind, path, pace, rig.stage,
		rig.took.packs, rig.took.seconds, rig.took.get("paid", 0), health, health * 60.0 / maxf(0.1, rig.took.seconds),
		rig.took.get("nothing", 0), rig.took.get("little", 0), rig.took.get("lot", 0)])
	if rig.throws.is_empty():
		return
	var middle := func(key: String) -> float: return Rig.median(rig.throws.map(func(thrown): return thrown[key]))
	print("throw | %s | %s | %.0f | %d thrown | %.1f m aside | %+.1f m along | %.1f m up | %+.1f m/s after a second" % [kind, path, pace,
		rig.throws.size(), middle.call("side"), middle.call("ahead"), middle.call("up"), middle.call("speed")])
