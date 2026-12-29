# smoke: solo timeout=600s fixed-fps=90 --table=park
extends SceneTree

# A ball heavy enough for its park breaks two of the Warden's pieces with one blow, but only in a round that repeats the
# one before. In the running game, in the last two parks where a blow on the open core counts, at 60, 90 and 120 Hz:
# (a) a ball just under the weight breaks one piece in every round;
# (b) a heavy one breaks two in the repeated round and one in all others, so every different round is still played;
# (c) nobody loses the last piece together with another one: the last round is always fought;
# (d) the second piece bursts by itself a moment after the first, and its low hit is heard then, deeper.
# (e) the ball tells its weight once, with the second piece;
# (f) a ball of half that weight breaks one piece in every round. In the park of the tubes his second fall leaves him open
#     in the bowl, away from the ball: one ram breaks him there, without a ride. A lighter ball has to ride.
# The other half-heavy rounds are in island_ram_test and perch_relay_test.
# The Warden who hangs from ropes is hit by a real ram in island_ram_test.
# PLANT --plant-heavy -> [park 4, 60 Hz: a ball just too light breaks one piece in every round], [park 4, 90 Hz: a ball just too light breaks one piece in every round], [park 4, 120 Hz: a ball just too light breaks one piece in every round], [park 6, 60 Hz: a ball just too light breaks one piece in every round], [park 6, 90 Hz: a ball just too light breaks one piece in every round], [park 6, 120 Hz: a ball just too light breaks one piece in every round]
# PLANT --plant-light -> [60 Hz, a half heavy ball: he lies open for one ram], [90 Hz, a half heavy ball: he lies open for one ram], [120 Hz, a half heavy ball: he lies open for one ram]
# PLANT --plant-never -> [park 4, 60 Hz: the heavy ball breaks two pieces in the repeated round only], [park 4, 90 Hz: the heavy ball breaks two pieces in the repeated round only], [park 4, 120 Hz: the heavy ball breaks two pieces in the repeated round only], [park 6, 60 Hz: the heavy ball breaks two pieces in the repeated round only], [park 6, 90 Hz: the heavy ball breaks two pieces in the repeated round only], [park 6, 120 Hz: the heavy ball breaks two pieces in the repeated round only]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const MonsterHeft := preload("res://src/combat/monster_heft.gd")
const CoreDischarge := preload("res://src/combat/core_discharge.gd")
const Warden := preload("res://src/combat/warden.gd")
const T := preload("res://tests/support/t.gd")

const ROUNDS := {4: [4, 3, 1], 6: [4, 2, 1]}
const ONE_BY_ONE := [4, 3, 2, 1]
const ROUND_S := 8.0
const BURST_S := 0.8
const LOW_HIT := "chunk_low"

var t := T.new("heavy_blow_test")
var game
var told := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.events.weight_told.connect(func(strength: float): told.append(strength))
	var rate := Engine.physics_ticks_per_second
	for stage: int in ROUNDS:
		for hz in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			var under: Dictionary = await _fight(stage, MonsterHeft.heavy_for_stage(stage) - 0.1)
			t.eq("park %d, %d Hz: a ball just too light breaks one piece in every round" % [stage, hz], under.rounds, ONE_BY_ONE)
			var over: Dictionary = await _fight(stage, MonsterHeft.heavy_for_stage(stage) + 0.1)
			t.eq("park %d, %d Hz: the heavy ball breaks two pieces in the repeated round only" % [stage, hz], over.rounds, ROUNDS[stage])
			t.check("park %d, %d Hz: the second piece bursts after the first" % [stage, hz], over.bursts.max() == 2 and under.bursts.max() == 1, "%s, one by one %s" % [over.bursts, under.bursts])
			t.check("park %d, %d Hz: and is heard, a low hit of its own" % [stage, hz], over.lows.max() == 2 and under.lows.max() == 1, "%s, one by one %s" % [over.lows, under.lows])
			t.check("park %d, %d Hz: the ball tells once that its weight took a second piece, a lighter one never" % [stage, hz], over.told == 1 and under.told == 0, "%d, light %d" % [over.told, under.told])
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _lying(hz)
	Engine.physics_ticks_per_second = rate
	StageLocks.active = locks
	game.free()
	await physics_frame
	quit(t.verdict())


# The pieces he has at the start of each round, and how often a piece burst.
func _fight(stage: int, heft: float) -> Dictionary:
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(stage) and is_instance_valid(game.flow.warden):
			break
	var warden = game.flow.warden
	_weigh(heft)
	await physics_frame
	var rounds := []
	var bursts := []
	var lows := []
	told.clear()
	while is_instance_valid(warden) and warden.chunks_left() > 0 and rounds.size() < 5:
		rounds.append(warden.chunks_left())
		# What he rolled over since the last round weighs too.
		_weigh(heft)
		if T.plant_active("--plant-heavy"):
			_weigh(1000.0)
		if T.plant_active("--plant-never"):
			_weigh(1.0)
		var mark: int = game.audio().cue_log_total
		await _strike(warden)
		bursts.append(await _bursts(warden))
		lows.append(game.audio().cues_since(mark).filter(func(cue: Array) -> bool: return cue[0] == "posture_changed" and cue[1] == LOW_HIT).size())
	return {"rounds": rounds, "bursts": bursts, "lows": lows, "told": told.count(Warden.HEAVY_TOLD)}


func _lying(hz: int) -> void:
	var half := MonsterHeft.middling_for_stage(4)
	for row: Array in [["light", half - 0.1, false], ["half heavy", half + 0.1, true]]:
		game.flow.enter_stage(4, Vector3.ZERO, false)
		for i in 2000:
			await physics_frame
			var there = game.flow.warden
			if i > 40 and game.ctx.terrain.is_ready(4) and is_instance_valid(there) and there.mount_driver.caisson != null:
				break
		var warden = game.flow.warden
		var fight = warden.mount_driver.caisson
		var name := "%d Hz, a %s ball" % [hz, row[0]]
		game.player.reset_to(fight.centre + Vector3(0, 3, -14), Vector3.ZERO)
		var left := []
		told.clear()
		for blow in 2:
			_weigh(1.0 if T.plant_active("--plant-light") else row[1])
			await _strike(warden)
			left.append(warden.chunks_left())
		t.eq(name + ": one piece a blow", left, [3, 2])
		var from: Vector3 = game.player.shown_position()
		var early := false
		for i in int(1.7 * hz):
			await physics_frame
			early = early or warden.staggered()
		t.check(name + ": he lies open for one ram" if row[2] else name + ": he calls it to the tubes", (fight.job() == "ram_warden") == row[2], fight.job())
		t.eq(name + ": tells its weight", told.size(), int(row[2]))
		if not row[2] or fight.job() != "ram_warden":
			continue
		t.check(name + ": not before he lies still", not early)
		for i in int(0.6 * hz):
			await physics_frame
		var way: Vector3 = (warden.global_position - from) * Vector3(1, 0, 1)
		t.check(name + ": the ball has to drive to him", way.length() > 20.0, "%.1f m" % way.length())
		game.player.reset_to(warden.global_position - way.normalized() * 12.0, way.normalized() * 24.0)
		for i in 2 * hz:
			await physics_frame
			if warden.chunks_left() < 2:
				break
		t.eq(name + ": one ram breaks him there", warden.chunks_left(), 1)


func _weigh(heft: float) -> void:
	game.run.mass = 0.0
	game.run.mass = (heft - game.run.heft()) / game.run.HEFT_PER_MASS


# The blow that breaks a piece in this park: the ball on the open core, or the thing it carries to him.
func _strike(warden) -> void:
	if warden.spec.get("strike_relay", false):
		warden.receive_strike()
		if warden.staggered():
			warden.finish_strike()
		return
	warden.open_guard(ROUND_S)
	await physics_frame
	await physics_frame
	var result: Dictionary = warden.judge_hit("ram", 1.0e5, true, 4)
	warden.apply_posture_hit(result)
	warden.take_damage(result.dealt)


# How often the light of a breaking piece starts from the beginning.
func _bursts(warden) -> int:
	var light: Material = warden.find_children("CoreDischarge", "", true, false)[0].material_override
	var out := 0
	var last := INF
	for i in int(BURST_S * Engine.physics_ticks_per_second):
		await physics_frame
		if not is_instance_valid(warden):
			break
		var now := float(light.get_shader_parameter("progress"))
		out += int(now < last)
		last = now
	return out
