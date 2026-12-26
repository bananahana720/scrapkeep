extends "res://tests/waking_foot_test.gd"

# smoke: timeout=900s fixed-fps=60 args=--table=park (every wait is counted in physics frames)

# PLANT --plant-late -> [on the last floor a ball off the climb is called within six seconds]
# PLANT --plant-at-once -> [and never before it has had three seconds to look]
# PLANT --plant-stays -> [whoever steers for the climb when the mark appears is not hit]

# The last floor of the Waking calls a ball that stays off the climb within six seconds of its opening, and not before it
# has had three seconds to look. The call is the slab he throws anyway: its mark is there on the tick of its sound, and
# nothing else is marked beside it. Whoever needs 0.45 s to see it and then only steers for the climb is not hit.
# Whoever makes for the climb at once gets there unhurt. Three pilots at 60, 90 and 120 Hz.
# Evidence limit: a player of one idea. The picture is not judged.

# Where the ball comes down: how far round, how far out, and from how high. Under the planks it starts below them.
const PLACES := {"in the middle": [2.5, 5.0, 9.0], "at the rim": [2.6, 31.0, 9.0], "in the lane": [-0.8, 21.5, 9.0], "under the high planks": [3.6, 21.5, 2.0]}
const WITHIN := 6.0
const LOOKS := 3.0
const REACTS := 0.45

var marks: Array[Dictionary] = []
var struck := 0
var opened := 0.0


func _run() -> void:
	var first := INF
	var last := 0.0
	var soon := INF
	var unmarked: Array[String] = []
	var hit: Array[String] = []
	var hurt: Array[String] = []
	var rode := 0
	for pilot in 3:
		await _boot(pilot)
		for hz: int in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			for place: String in PLACES:
				var name_of := "%s, %s, %d Hz" % [game.flow.classes[pilot].id, place, hz]
				var landed := await _open(PLACES[place])
				await _until_marked(WITHIN + 6.0)
				var came: float = marks[0].at - opened if not marks.is_empty() else INF
				first = minf(first, came)
				last = maxf(last, came)
				soon = minf(soon, marks[0].at - landed if not marks.is_empty() else INF)
				if marks.is_empty() or marks[0].hazards != 1:
					unmarked.append("%s: %s" % [name_of, marks])
				await _steer(1.6, REACTS)
				if struck > 0:
					hit.append(name_of)
				await _open(PLACES[place])
				rode += int(await _climbs(12.0))
				if struck > 0:
					hurt.append("%s: %d" % [name_of, struck])
		game.free()
	Engine.physics_ticks_per_second = 90
	print("last floor: the first mark comes %.2f to %.2f s after it opens, at the soonest %.2f s after the landing" % [first, last, soon])
	t.check("on the last floor a ball off the climb is called within six seconds", last <= WITHIN, "%.2f s" % last)
	t.check("and never before it has had three seconds to look", soon >= LOOKS, "%.2f s" % soon)
	t.check("the mark is there with its sound, and only that one", unmarked.is_empty(), "; ".join(unmarked.slice(0, 4)))
	t.check("whoever steers for the climb when the mark appears is not hit", hit.is_empty(), "; ".join(hit.slice(0, 6)))
	t.check("whoever makes for the climb at once is on it", rode == 36, "%d of 36" % rode)
	t.check("and is not hurt on the way", hurt.is_empty(), "; ".join(hurt.slice(0, 6)))
	quit(t.verdict())


func _boot(pilot: int) -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = hands
	game.flow.press_start()
	game.flow.choose_class(pilot)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	game.events.boss_attack_telegraphed.connect(func(_id: String, _seconds: float) -> void: _note.call_deferred(boss.clock))
	game.events.player_hit.connect(func(_amount: float, _source: String) -> void: struck += 1)


func _note(at: float) -> void:
	marks.append({"at": at, "hazards": boss.active_hazards().size()})


# Opens the last floor over this place and waits for the landing. Says when that was.
func _open(place: Array) -> float:
	hands.hold = {}
	boss.exit_arena()
	await physics_frame
	boss.enter_arena(Vector3.ZERO)
	game.flow.in_arena = true
	f = boss.floors
	boss.jump_to_phase(4)
	opened = boss.clock
	marks.clear()
	struck = 0
	ball.reset_to(boss.arena_center() + _at(place[0], place[1]) + Vector3.UP * place[2], Vector3.ZERO)
	while boss.falling() and boss.clock - opened < 4.0:
		await physics_frame
	if T.plant_active("--plant-late"):
		f.stray = -Floors.STRAY_READS
	if T.plant_active("--plant-at-once"):
		f.stray = Floors.STRAY_AFTER
	return boss.clock


func _until_marked(most_s: float) -> void:
	for i in int(most_s * Engine.physics_ticks_per_second):
		await physics_frame
		if not marks.is_empty():
			if T.plant_active("--plant-stays"):
				# Whoever does not steer is hit.
				ball.source = Intent.Scripted.new()
			return


# After `waits` seconds it goes where the climb is, by its look and forward alone.
func _steer(seconds: float, waits: float) -> void:
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		if i < waits * Engine.physics_ticks_per_second:
			continue
		_look(f.way_to_foot(_rel()))
		hands.hold = {"move": Vector2(0, 1)}
	hands.hold = {}
