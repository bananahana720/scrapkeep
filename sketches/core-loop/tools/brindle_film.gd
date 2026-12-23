extends SceneTree
# One whole fight against Admiral Brindle, played by the test pilot and seen through the ball's own camera, from
# the drop into the Slag Bowl to sixteen seconds past the end. There is no save: every run starts from the same
# new game, with the ball at 150 health on stage 2.
# godot --path sketches/core-loop --resolution 1280x720 --fixed-fps 30 --write-movie <film.avi> \
#   --script res://tools/brindle_film.gd -- --seed=1 --band=learner
# --band is learner, novice or expert. Without --write-movie and with --headless it only plays the fight.
# It prints one line per phase and at the end "FILM seed <n> WON|DIED|OPEN".

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const SkillBand := preload("res://tools/skill_band.gd")
const BotOptions := preload("res://tools/bot_options.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const HZ := 90
const HEALTH := 150.0
const LONGEST := 300.0
const AFTER := 16.0
const CLASSES := ["tally", "tarn", "runner_gunner", "demolitions_caster"]

var _seed := 1
var _band := "learner"
var _game
var _pilot
var _boss
var _ticks := 0
var _phase := 0
var _won_at := -1.0
var _low := HEALTH


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--band="):
			_band = arg.trim_prefix("--band=")
	if not _band in SkillBand.BANDS:
		printerr("no pilot named '%s'" % _band)
		quit(2)
		return
	SimClock.ticks = true
	seed(_seed * 7919)
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(delta: float) -> bool:
	if _game == null or _game.flow == null:
		return false
	if _pilot == null:
		Engine.physics_ticks_per_second = HZ
		_pilot = BotDriver.new(_game, "skipper", _seed)
		_pilot.class_index = BotDriver.class_index_for(_seed, CLASSES[_seed % CLASSES.size()])
		_pilot.band = SkillBand.make(_band, 3, _seed)
		_pilot.start()
		return false
	if _boss == null:
		_game.run.enter_stage(2)
		_game.flow.enter_boss(Vector3(13.0 + _seed % 5, 0.0, _seed % 6 - 2.5))
		_boss = _game.ctx.boss
		BotOptions.new({"gate": "1"}, self).apply_audio(_game.presentation.audio)
		_game.run.max_hp = HEALTH
		_game.run.heal(HEALTH)
		return false
	_ticks += 1
	var now := float(_ticks) / HZ
	if _won_at >= 0.0:
		if now - _won_at < 4.0:
			_pilot.tick(delta)
		if now - _won_at > AFTER:
			quit(0)
		return false
	var over: bool = _pilot.tick(delta)
	if _boss.state == _boss.DEFEATED:
		_won_at = now
		_say("WON", now)
		return false
	_low = minf(_low, _game.run.hp)
	if _boss.phase != _phase:
		_phase = _boss.phase
		print("FILM seed %d phase %d at %.1f s, health %.0f" % [_seed, _phase, now, _game.run.hp])
	if over or _game.flow.state_name() == "dead" or now > LONGEST:
		_say("DIED" if _game.flow.state_name() == "dead" or _game.run.hp <= 0.0 else "OPEN", now)
		quit(1)
	return false


func _say(end: String, now: float) -> void:
	print("FILM seed %d %s at %.1f s, lowest health %.0f of %.0f" % [_seed, end, now, _low, HEALTH])
