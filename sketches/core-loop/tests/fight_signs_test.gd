# smoke: solo fixed-fps=90 timeout=900s
extends SceneTree

# How much moves or points on the screen in a real fight. In every park the bot fights the Warden, and every tick the
# signs of the display and those drawn in the park are counted together (_fight_messages):
# (a) above five, everything that can wait waits: the place to hit, what is out of the picture, keys, the hook's ring,
#     who dealt the last blow and the chain. Only red marks and the way out of them are never held back, however many;
# (b) no trick, pickup line, rack name or side job's mark is up in the fight;
# (c) both are back after it, and a line for something won in the fight is said then.
# --stage=N plays one park only, --s=N that many seconds of its fight.

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const MessageRoom := preload("res://src/ui/message_room.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := 6
const FIGHT_S := 30.0
const LEAST_S := 8.0
const START_M := 45.0
const START_MPS := 12.0
# A sign that gives way fades out this long at most.
const LEAVES_S := 0.3
# What stood when the fight began has this long to go.
const SETTLES_S := 1.5
const ALWAYS := ["red mark", "blow", "danger", "way out", "stop ring", "needle"]
const NEVER := ["trick", "pickup", "rack"]
const BACK_WITHIN_S := 5.0
const GOT := "Longer rope"
const GOT_S := 2.0
const JOB := {"box": Rect2(10.0, 10.0, 40.0, 40.0), "job": true, "color": Color.WHITE}

var _t := T.new("fight_signs_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _asked(name: String, usual: float) -> float:
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with("--%s=" % name):
			return float(arg.get_slice("=", 1))
	return usual


func _run() -> void:
	SimClock.ticks = true
	seed(1)
	var only := int(_asked("stage", 0.0))
	for stage in range(1, PARKS + 1):
		if only in [0, stage]:
			await _park(stage)
	SimClock.ticks = false
	quit(_t.verdict())


func _park(stage: int) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	var bot := BotDriver.new(_game, "skipper", 1)
	_game.presentation.audio.bake_now()
	bot.start()
	_game.flow.force_warden = true
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	while not _game.ctx.terrain.rows_ready(stage):
		await physics_frame
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	var warden: Node3D = _game.flow.warden
	var out: Vector3 = (_game.player.shown_position() - warden.global_position).slide(Vector3.UP).normalized()
	var from := warden.global_position + out * START_M
	_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.2), -out * START_MPS)
	await _fight(stage, bot)
	await _after(stage)
	_game.free()
	await process_frame


func _fight(stage: int, bot) -> void:
	var tag := "park %d: " % stage
	var hud = _game.hud
	var tick := 1.0 / Engine.physics_ticks_per_second
	var fought := 0.0
	var most := 0
	var crowded := 0.0
	var over := 0.0
	var longest := 0.0
	var what: Array[String] = []
	var wrong := {}
	var jobs := 0
	var before := 0.0
	while before < _asked("s", FIGHT_S) and _game.flow.state_name() in ["stage", "beacon"] and is_instance_valid(_game.flow.warden):
		before += tick
		_game.run.hp = maxf(_game.run.hp, _game.run.max_hp * 0.4)
		bot.tick(tick)
		await physics_frame
		if not hud.boss_bar_up():
			over = 0.0
			continue
		fought += tick
		var up: Array[String] = _fight_messages(hud)
		most = maxi(most, up.size())
		var could: Array[String] = up.filter(func(message): return not message in ALWAYS)
		if up.size() > MessageRoom.LIMIT:
			crowded += tick
		over = over + tick if up.size() > MessageRoom.LIMIT and not could.is_empty() else 0.0
		if over > longest:
			longest = over
			what = up
		if fought > SETTLES_S:
			for message in up:
				if message in NEVER:
					wrong[message] = true
			jobs += hud.edge_markers.shown().filter(func(mark): return mark.get("job", false)).size()
	print("fight signs: park %d, %.1f s of fight, at most %d at once, above %d for %.1f s" % [stage, fought, most, MessageRoom.LIMIT, crowded])
	_t.check(tag + "the bot fights the Warden", fought >= LEAST_S, "%.1f s" % fought)
	_t.check(tag + "above five, all that can wait has gone", longest <= LEAVES_S, "%.2f s with %s" % [longest, what])
	_t.eq(tag + "no trick, pickup line or rack name in the fight", wrong.keys(), [])
	_t.eq(tag + "and no mark of a side job", jobs, 0)


func _fight_messages(hud) -> Array[String]:
	var out: Array[String] = hud.moving_messages()
	var cam: Camera3D = _game.camera.cam
	var screen := root.get_visible_rect()
	var red := 0
	for mark in get_nodes_in_group(Threat.GROUP):
		if mark is Node3D and mark.is_visible_in_tree() and not cam.is_position_behind(mark.global_position) \
				and screen.has_point(cam.unproject_position(mark.global_position)):
			red += 1
			out.append("red mark")
			if red == MessageRoom.LIMIT:
				break
	for mark in hud.edge_markers.shown():
		out.append("blow" if mark.get("head", "") == EdgeMarkers.BLOW else "mark")
	if hud.chain_counter.visible:
		out.append("chain")
	var rig: Node3D = _game.presentation.grapple_rig
	if rig != null:
		var rings := [rig.find_child("FieldSocket", true, false), rig.find_child("MachineRing", true, false)]
		if not rings.any(func(ring): return ring != null and ring.holding()) and rings.any(func(ring): return ring != null and ring.visible):
			out.append("hook")
	return out


func _after(stage: int) -> void:
	var tag := "park %d: " % stage
	var hud = _game.hud
	var busy = _game.ctx.screen_busy
	var waited := false
	if is_instance_valid(_game.flow.warden) and hud.boss_bar_up():
		busy.drop_all()
		_t.check(tag + "a note says nothing in the fight", not busy.claim_note("fight_signs_test"))
		_t.eq(tag + "a side job's mark steps back", hud.edge_markers.make_room.call([JOB] as Array[Dictionary], MessageRoom.BACK_S), [])
		waited = true
		hud.pickup_lines.forget()
		hud.pickup_lines.show_line(GOT, Color.WHITE, 0, GOT_S)
		hud.pickup_lines.step(0.0)
		_t.eq(tag + "a line for something won waits", Array(hud.pickup_lines.drawn_words()), [])
		_game.flow.unseal()
	busy.fight_over()
	if hud.boss_plate != null:
		hud.boss_plate.unbind()
	busy.drop_all()
	_t.check(tag + "after it a note is heard again", not busy.named_fight() and busy.claim_note("fight_signs_test"))
	busy.drop_all()
	hud.pickup_lines.step(0.0)
	_t.check(tag + "and says then what was won", not waited or GOT in hud.pickup_lines.drawn_words(), str(hud.pickup_lines.drawn_words()))
	hud.edge_markers.engaged = false
	hud.edge_markers.foe = null
	# The last of the fight may still be on the screen: danger, a hit, a key.
	var back := false
	for i in int(BACK_WITHIN_S * Engine.physics_ticks_per_second):
		await physics_frame
		back = hud.edge_markers.make_room.call([JOB] as Array[Dictionary], 1.0 / Engine.physics_ticks_per_second).size() == 1
		if back:
			break
	_t.check(tag + "and the side job's mark is back", back, str(hud.moving_messages()))
