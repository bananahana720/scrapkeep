# smoke: solo timeout=600s fixed-fps=90 --table=park
extends SceneTree

# A ball heavy enough for its park breaks two of the Warden's pieces with one blow, but only in a round that repeats the
# one before. In the running game, in the last two parks where a blow on the open core counts, at 60, 90 and 120 Hz:
# (a) a ball just under the weight breaks one piece in every round;
# (b) a heavy one breaks two in the repeated round and one in all others, so every different round is still played;
# (c) nobody loses the last piece together with another one: the last round is always fought;
# (d) the second piece bursts by itself a moment after the first, and its low hit is heard then, deeper.
# The Warden who hangs from ropes is hit by a real ram in island_ram_test.
# PLANT --plant-heavy -> [a ball just too light breaks one piece in every round]
# PLANT --plant-never -> [the heavy ball breaks two pieces in the repeated round only]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const MonsterHeft := preload("res://src/combat/monster_heft.gd")
const CoreDischarge := preload("res://src/combat/core_discharge.gd")
const T := preload("res://tests/support/t.gd")

const ROUNDS := {4: [4, 3, 1], 6: [4, 2, 1]}
const ONE_BY_ONE := [4, 3, 2, 1]
const ROUND_S := 8.0
const BURST_S := 0.8
const LOW_HIT := "chunk_low"

var t := T.new("heavy_blow_test")
var game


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
	return {"rounds": rounds, "bursts": bursts, "lows": lows}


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
