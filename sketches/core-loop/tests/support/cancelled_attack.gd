extends SceneTree

# An attack that is called off takes its warning with it: a moment later no mark of it lies on the ground and none of its
# sounds goes on. Each cancelled_attack_*_test.gd takes its part: every machine that attacks and every elite trick, called
# off by a hard shove, by a kill or because the machine is taken away, and in its second blow too.
# The engine plays a sound in real time, and here a second of the game takes as long as the computer needs. So every sound
# is held until the game has counted its length: what goes on and what has ended is the same on every computer.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Affixes := preload("res://src/combat/elite_affixes.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Roster := preload("res://src/combat/roster.gd")
const T := preload("res://tests/support/t.gd")
const PlantLines := preload("res://tests/support/plant_lines.gd")
const PARTS := 2
# A mark and its sounds go in one step, so the rate cannot matter.
const RATE := 60
const WAYS := ["broken off", "killed", "taken away", "broken off in the next blow"]
# These never attack a ball that stands on this spot, so there is nothing to call off.
const SILENT_KINDS := ["linker", "mind_hand", "foreman", "splitter", "vault"]
const LIMIT_S := 9.0
# How far a warning has come when it is called off, and how soon after that all of it has to be gone.
const INTO_IT := 0.35
const GONE_S := 0.25
const OFF_M := 9.0
# Each plant takes a line out of the game: a mark stays when its attack ends, a sound does not go with its mark.
const PLANTS := {
	"--plant-mark": ["res://src/combat/enemy.gd", "		_telegraph.queue_free()\n", "		pass\n"],
	"--plant-sound": ["res://src/presentation/audio.gd", "if not added.is_empty() and ", "if false and "],
}

var game: Game
var audio: Node
var t: T
var ball := Vector3.ZERO
var unseen := []
# The sounds that play, as number: [speaker, the frame it ends in], and a copy without an end for each.
var _sounding := {}
var _endless := {}


func _initialize() -> void:
	PlantLines.lay(PLANTS)
	_run.call_deferred()


func _run() -> void:
	pass


func start_game() -> void:
	@warning_ignore("unsafe_method_access")
	t = T.new(get_script().resource_path.get_file().get_basename())
	Engine.physics_ticks_per_second = RATE
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(word.trim_prefix("--hz="))
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null or game.presentation == null:
		await physics_frame
	@warning_ignore("return_value_discarded")
	physics_frame.connect(_keep_sounds)
	game.ctx.calm = true
	game.ctx.rng.seed = 11
	game.player.source = Intent.Scripted.new()
	@warning_ignore("unsafe_method_access")
	game.flow.press_start()
	@warning_ignore("unsafe_method_access")
	game.flow.choose_class(0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float) -> void: pass
	audio = game.presentation.audio
	@warning_ignore("unsafe_method_access")
	audio.bake_now()
	@warning_ignore("unsafe_property_access")
	audio.allow_spatial_without_live_output = true
	@warning_ignore("unsafe_method_access")
	ball = game.ctx.terrain.drop_point(169.0, 481.0, 1.05)


# Every PARTS-th machine from this one on.
func call_off_machines(part: int) -> void:
	await start_game()
	var kinds: Array = Roster.ROWS.keys().filter(func(kind: String) -> bool: return Roster.built(kind) and not Roster.is_warden_or_boss(kind))
	kinds = kinds.filter(func(kind: String) -> bool: return not kind in SILENT_KINDS)
	for i in kinds.size():
		if i % PARTS == part:
			for way: String in WAYS:
				await _case(kinds[i], "", way)
	_all_attacked()


func call_off_elites() -> void:
	await start_game()
	for affix: String in Affixes.ROWS:
		for way: String in ["broken off", "killed", "taken away"]:
			await _case("plated_brute", affix, way)
	_all_attacked()


func _all_attacked() -> void:
	unseen = unseen.filter(func(called: String) -> bool: return not called.ends_with(WAYS[3]))
	@warning_ignore("return_value_discarded")
	t.eq("every machine did attack", unseen, [])
	_clear()
	game.free()


func _clear() -> void:
	for group: String in ["enemy", "enemy_shot", "telegraph"]:
		for node in get_nodes_in_group(group):
			if is_instance_valid(node):
				node.free()
	if root.has_meta("attack_budget_last"):
		root.remove_meta("attack_budget_last")


func _case(kind: String, affix: String, how: String) -> void:
	_clear()
	var rate := Engine.physics_ticks_per_second
	@warning_ignore("unsafe_method_access")
	game.run.set_max_hp(99999.0)
	@warning_ignore("unsafe_method_access")
	game.player.reset_to(ball)
	@warning_ignore("unsafe_method_access")
	var foe: Node3D = game.ctx.spawner.spawn_enemy(kind, game.ctx.terrain.drop_point(ball.x + OFF_M, ball.z, 1.8))
	if foe == null:
		unseen.append(kind + ", not made")
		return
	if affix != "":
		@warning_ignore("return_value_discarded")
		Affixes.apply_to_enemy(foe, affix)
	var called := ("%s %s, %s" % [affix, kind, how]).strip_edges()
	var marks := {}
	var began_seq := -1
	@warning_ignore("unsafe_property_access", "unsafe_method_access")
	foe.world_root.set_meta(AttackBudget.OFF_META, true)
	for frame in int(LIMIT_S * rate):
		@warning_ignore("unsafe_method_access")
		game.camera.snap(Vector3.RIGHT)
		game.player.source.hold = {"brake_held": true}
		if "hp" in foe:
			@warning_ignore("unsafe_property_access")
			foe.hp = 1.0e6
		# Its pause before a blow shows nothing here.
		for pause: String in ["_rest", "_elite_rest"]:
			if pause in foe:
				foe.set(pause, 0.0)
		await physics_frame
		if not is_instance_valid(foe):
			break
		var mark: Variant = _mark_of(foe, affix)
		@warning_ignore("unsafe_method_access")
		var facts: Dictionary = foe.attack_facts() if affix == "" and mark == null and foe.has_method("attack_facts") else {}
		var winding: bool = facts.get("phase", "") == "windup"
		if mark == null and not winding:
			began_seq = _newest_sound() if began_seq < 0 or marks.is_empty() else began_seq
			continue
		@warning_ignore("unsafe_method_access")
		marks[mark.get_instance_id() if mark != null else -int(facts["instance"])] = true
		if float(facts["progress"] if winding else mark.progress) < INTO_IT or (how == WAYS[3] and marks.size() < 2):
			continue
		await _call_off(called, foe, how, began_seq)
		return
	unseen.append(called)


# The mark that warns, of an elite only its own trick.
func _mark_of(foe: Node3D, affix: String) -> Node3D:
	@warning_ignore("unsafe_method_access")
	var mark: Variant = foe.telegraph() if foe.has_method("telegraph") else null
	if not is_instance_valid(mark) or (affix != "" and mark.mechanic_tag != Affixes.ROWS[affix]["mechanic_tag"]):
		return null
	return mark


# Holds each new sound, and ends it when the game has counted its length.
func _keep_sounds() -> void:
	if not is_instance_valid(audio):
		return
	var now := Engine.get_physics_frames()
	@warning_ignore("unsafe_method_access")
	for slot: Dictionary in audio.spatial_slots():
		var number := int(slot["seq"])
		var speaker: AudioStreamPlayer3D = slot["player"]
		if slot["sound"] == "" or not slot["playing"] or _sounding.has(number) or not speaker.stream is AudioStreamWAV:
			continue
		var sound: AudioStreamWAV = speaker.stream
		if sound.loop_mode != AudioStreamWAV.LOOP_DISABLED:
			continue
		var seconds := sound.get_length() / speaker.pitch_scale
		_sounding[number] = [speaker, now + ceili(seconds * Engine.physics_ticks_per_second)]
		if not _endless.has(sound):
			var held: AudioStreamWAV = sound.duplicate()
			held.loop_mode = AudioStreamWAV.LOOP_FORWARD
			held.loop_end = int(sound.get_length() * sound.mix_rate)
			_endless[sound] = held
		speaker.stream = _endless[sound]
		speaker.play()
	for number: int in _sounding.keys():
		if now >= int(_sounding[number][1]):
			var speaker: AudioStreamPlayer3D = _sounding[number][0]
			@warning_ignore("unsafe_method_access")
			if audio.spatial_slots().any(func(slot: Dictionary) -> bool: return slot["player"] == speaker and int(slot["seq"]) == number):
				speaker.stop()
			@warning_ignore("return_value_discarded")
			_sounding.erase(number)


func _newest_sound() -> int:
	var newest := 0
	@warning_ignore("unsafe_method_access")
	for slot: Dictionary in audio.spatial_slots():
		newest = maxi(newest, int(slot["seq"]))
	return newest


func _call_off(called: String, foe: Node3D, how: String, began_seq: int) -> void:
	@warning_ignore("unsafe_method_access", "unsafe_property_access")
	var marks := get_nodes_in_group("telegraph").filter(func(mark: Node) -> bool: return mark.is_hostile() and mark.progress < 1.0)
	var ended_seq := _newest_sound()
	match how:
		"killed":
			@warning_ignore("unsafe_property_access")
			foe.hp = 1.0
			@warning_ignore("unsafe_method_access")
			foe.take_damage(1.0e7)
		"taken away":
			foe.queue_free()
		_:
			@warning_ignore("unsafe_method_access")
			foe.drop_everything()
	foe = null
	for frame in int(GONE_S * Engine.physics_ticks_per_second):
		await physics_frame
	@warning_ignore("unsafe_method_access")
	marks = marks.filter(func(mark: Variant) -> bool: return is_instance_valid(mark) and mark.is_inside_tree() and mark.visible)
	@warning_ignore("return_value_discarded")
	t.eq("%s: no mark stays" % called, marks.size(), 0)
	var sounds := []
	@warning_ignore("unsafe_method_access")
	for slot: Dictionary in audio.spatial_slots():
		if int(slot["seq"]) > began_seq and int(slot["seq"]) <= ended_seq and slot["playing"] and slot["player"].playing and String(slot["kind"]).begins_with("threat"):
			sounds.append("%s/%s" % [slot["kind"], slot["sound"]])
	@warning_ignore("return_value_discarded")
	t.eq("%s: no sound goes on" % called, sounds, [])
