extends SceneTree

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-old-bar -> [every plate that goes shortens the bar on the same tick]
# PLANT --plant-no-grace -> [whoever hops over the broom may land behind it]

# The third floor of the Waking: a plate the broom takes gives its notch in the bar on the same tick, the
# one at which the broom turns as well, and a plate that would give none stays where it is.
# Evidence limit: the rules, and the length the bar is drawn at, not pixels.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("waking_third_floor_test")


func _initialize() -> void:
	for hz: int in [60, 90, 120]:
		_plates(hz)
		_hop(hz)
	_live.call_deferred()


# How the bar draws the piece of this floor. The old bar broke it into two to four shards.
static func _drawn(f: Floors) -> float:
	if T.plant_active("--plant-old-bar"):
		return 10.0 * (6 - BossPlate.shards(Rect2(0, 0, 51, 14), f.floor_share()).size())
	return BossPlate.rest_of(Rect2(0, 0, 51, 14), minf(f.floor_share(), 0.99))[1].x


func _plates(hz: int) -> void:
	var f := Floors.new()
	f.descend(2)
	for i in Floors.LEAVES:
		f.lockout = 0.0
		f.last_struck = -1
		f.strike(Floors.spoke(i) * Floors.RING, true, 0.0)
	var mute := []
	var steps := []
	var turned := -1
	for i in 40 * hz:
		var gone: int = f.leaves.count(Floors.TORN)
		var was := _drawn(f)
		var cue := f.tick(1.0 / hz, Vector3.ZERO)
		if f.leaves.count(Floors.TORN) == gone:
			continue
		if cue == "reverse":
			turned = steps.size()
		steps.append(snappedf(was - _drawn(f), 0.1))
		if _drawn(f) > was - 4.0:
			mute.append(steps.size())
	t.check("every plate that goes shortens the bar on the same tick at %d Hz" % hz if hz != 90 else "every plate that goes shortens the bar on the same tick",
		mute.is_empty() and steps.size() == Floors.THROWN, "pixels %s, none at plate %s" % [steps, mute])
	t.eq("the broom turned at the third at %d Hz" % hz, turned, 2)
	t.check("a plate that cannot count any more stays at %d Hz" % hz, f.leaves.count(Floors.CRACK) == 1 and f.floor_share() < 0.95, "%s" % [f.leaves])


# Above the arm as it passes, then down. A quarter of a second later the ground is as dangerous as ever.
func _hop(hz: int) -> void:
	var f := Floors.new()
	f.descend(2)
	f.age = Floors.BROOM_START + 1.0
	var arm := Vector3.BACK.rotated(Vector3.UP, f.broom) * 18.0
	f.ball_at = arm
	var over := f.brush_hits(arm, Vector3.ZERO, 2.4)
	f.age += 0.2
	if T.plant_active("--plant-no-grace"):
		f.hopped = -INF
	var landed := f.brush_hits(arm, Vector3.ZERO, 1.0)
	f.age += 0.1
	var later := f.brush_hits(arm, Vector3.ZERO, 1.0)
	t.check("whoever hops over the broom may land behind it" if hz == 90 else "and at %d Hz" % hz, not over and not landed, "over %s, landed %s" % [over, landed])
	t.check("but not stand in it at %d Hz" % hz, later)


# In the running game: the plate at the turn is heard like the others, and the bar is shorter at once.
func _live() -> void:
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	var boss = Harness.module(game, 2)
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	boss.jump_to_phase(3)
	for i in 60:
		await physics_frame
	var f: Floors = boss.floors
	var next := posmod(ceili(f.broom / Floors.ARC + 0.2), Floors.LEAVES)
	f.swept = Floors.FIRST_PASS - 1
	f.leaves[next] = Floors.CRACK
	await physics_frame
	var plate = game.hud.boss_plate
	var before: float = plate.worked()
	var mark: int = game.presentation.audio.cue_log_total
	for i in 10 * Engine.physics_ticks_per_second:
		await physics_frame
		if f.leaves[next] == Floors.TORN:
			break
	t.check("at the turn the bar is shorter at once", f.reversing > 0.0 and plate.worked() > before + 0.1, "%.2f to %.2f" % [before, plate.worked()])
	await physics_frame
	var heard: Array = game.presentation.audio.cues_since(mark).map(func(cue): return String(cue[1]))
	t.check("and the plate is heard", heard.has("seal_ratchet"), str(heard))
	f.leaves.fill(Floors.TORN)
	for swept: int in [Floors.THROWN - 1, Floors.THROWN]:
		f.swept = swept
		t.eq("the job with %d plates swept" % swept, boss.goal_words(), "Smash through a hole" if swept == Floors.THROWN else "Crack plates, dodge sweeper")
	game.free()
	quit(t.verdict())
