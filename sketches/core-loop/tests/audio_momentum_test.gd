# smoke: solo timeout=180s
extends SceneTree

const Game := preload("res://src/game.gd")
const Bot := preload("res://tools/bot_driver.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Audio := preload("res://src/presentation/audio.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const T := preload("res://tests/support/t.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")

# The music is a second controller output (INTEGRATION section 2): the drum stem follows
# rolling speed and the lead stem follows the kill chain. A bot run drives the real
# feed, and the same values drive the band's faders.

var t := T.new("audio_momentum_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	_fader_table()
	_roll_table()
	_roll_swell()
	_roll_heard()
	_comes_down_from_landing()
	await _bot_run()
	quit(t.verdict())


func _seq() -> Ace:
	var seq := Ace.new("res://assets/music_ace/title/manifest.json")
	seq.parameter_enabled = true
	seq.mode = "level"
	return seq


func _fader_table() -> void:
	var seq := _seq()
	seq.parameters = {"threat": 0.0, "armour": 1.0, "speed": 0.0, "chain": 0.0}
	t.eq("standing still silences the drums", seq.parameter_gain("drums"), 0.0)
	t.eq("standing still leaves the bass", seq.parameter_gain("bass"), 1.0)
	t.eq("no chain leaves the lead at its shelf floor", seq.parameter_gain("other"), Ace.LEAD_FLOOR)
	seq.parameters.speed = Ace.DRUMS_IN_SPEED
	t.eq("drums stay out at a quarter of top speed", seq.parameter_gain("drums"), 0.0)
	seq.parameters.speed = 0.375
	t.near("drums are half in between", seq.parameter_gain("drums"), 0.5, 0.001)
	seq.parameters.speed = Ace.DRUMS_FULL_SPEED
	t.eq("drums are full at half top speed", seq.parameter_gain("drums"), 1.0)
	seq.parameters.chain = Audio.chain_fader(2)
	t.near("the sax hook lifts a third of the way at chain 2", seq.parameter_gain("other"), lerpf(Ace.LEAD_FLOOR, 1.0, 1.0 / 3.0), 0.001)
	seq.parameters.chain = Audio.chain_fader(4)
	t.eq("the lead is full at chain 4", seq.parameter_gain("other"), 1.0)
	seq.parameters.chain = Audio.chain_fader(1)
	t.eq("a chain of one is no chain", seq.parameter_gain("other"), Ace.LEAD_FLOOR)
	seq.parameters.erase("speed")
	t.eq("a feed without speed leaves the drums alone", seq.parameter_gain("drums"), 1.0)
	seq.parameters.speed = 0.0
	seq.mode = "warden"
	t.eq("a boss keeps the full kit at speed zero", seq.parameter_gain("drums"), 1.0)


# While the ball only rolls the drums and the bass sit back. They are whole again when the mix calls it a fight.
func _roll_table() -> void:
	var seq := _seq()
	seq.parameters = {"threat": 0.0, "speed": 1.0}
	for stem in Ace.ROLL_DB:
		t.near("%s sit back while the ball only rolls" % stem, linear_to_db(seq.roll_gain(stem)), Ace.ROLL_DB[stem], 0.01)
		seq.pressure = MixRows.COMBAT_ON
		t.eq("%s are whole in a fight" % stem, seq.roll_gain(stem), 1.0)
		seq.pressure = 0.0
	t.eq("the tune does not sit back", seq.roll_gain("other"), 1.0)
	seq.set_ultimate_lift(true)
	t.eq("an ultimate brings the drums back", seq.roll_gain("drums"), 1.0)
	seq.set_ultimate_lift(false)
	seq.mode = "warden"
	t.eq("a Warden's band never sits back", seq.roll_gain("drums"), 1.0)
	seq.mode = "level"
	seq.parameters = {"threat": 0.0}
	t.eq("a tune played outside a run is whole", seq.roll_gain("drums"), 1.0)


# A fight that starts brings both back within a beat, one that ends lets them go over two bars. The band changes
# its section at the same moment, and that must not turn the swell into a jump.
func _roll_swell() -> void:
	var seq := Ace.new("res://assets/music_ace/title/manifest.json")
	seq.parameter_enabled = true
	seq.native_mode = true
	var roll := {"threat": 0.0, "speed": 1.0, "chain": 0.0}
	seq.parameters = roll
	seq.start_level(0)
	seq.step_native(seq.grid_bar * 3)
	for step: Array in [["starts", {"threat": 0.9, "speed": 1.0, "chain": 0.0}, seq.grid_beat, false], ["ends", roll, seq.grid_bar * 2, true]]:
		var section := seq.section
		seq.commit_parameters(seq.clock, step[1], false, false, "")
		seq.step_native(int(step[2]) / 2)
		for stem: String in Ace.ROLL_DB:
			var low := db_to_linear(Ace.ROLL_DB[stem])
			t.near("a fight that %s has the %s half way after half the time" % [step[0], stem], seq.roll_level[stem], (1.0 + low) / 2.0, 0.02)
		seq.step_native(int(step[2]) / 2 + 64)
		for v in seq.voices:
			if Ace.ROLL_DB.has(v.stem):
				var level: float = db_to_linear(Ace.ROLL_DB[v.stem]) if step[3] else 1.0
				t.check("and the %s' player there after it" % v.stem, v.gain > 0.1 and absf(v.effective_gain - v.gain * level) < 0.005, "player %.3f, voice %.3f, wanted share %.3f" % [v.effective_gain, v.gain, level])
		if not step[3]:
			t.check("the fight changed the section", seq.section != section, "%s to %s" % [section, seq.section])


# After a landing's drop the rolling band starts whole and comes down evenly over eight bars.
func _comes_down_from_landing() -> void:
	var seq := Ace.new("res://assets/music_ace/title/manifest.json")
	seq.parameter_enabled = true
	seq.native_mode = true
	seq.parameters = {"threat": 0.0, "speed": 1.0, "chain": 0.0}
	seq.start_level(0)
	seq.arrive()
	var bars := 0
	for part: Array in [[1, 0.875], [4, 0.5], [9, 0.0]]:
		seq.step_native(seq.grid_bar * (int(part[0]) - bars))
		bars = part[0]
		t.near("%d bars after landing" % bars, seq.arrival, part[1], 0.01)
		for stem: String in Ace.ROLL_DB:
			t.near("%d bars after landing, the %s" % [bars, stem], seq.roll_level[stem], lerpf(db_to_linear(Ace.ROLL_DB[stem]), 1.0, part[1]), 0.02)
	seq.arrive()
	seq.start_level(seq.clock)
	t.eq("a new start is no landing", seq.arrival, 0.0)
	t.eq("the landing starts at full level", MixRows.state_db("roam", "Music") + MixRows.arrival_db("roam", "Music", 1.0), 0.0)
	t.eq("and ends at the rolling row", MixRows.arrival_db("roam", "Music", 0.0), 0.0)
	t.eq("a Warden's level is left alone", MixRows.arrival_db("miniboss", "Music", 1.0), 0.0)


# The same bars of the same section, heard while rolling and as played outside a run.
func _roll_heard() -> void:
	for stem: String in Ace.ROLL_DB:
		var energy := []
		for feed: Dictionary in [{"threat": 0.0, "chain": 0.0}, {"threat": 0.0, "speed": 1.0, "chain": 0.0}]:
			var seq := Ace.new("res://assets/music_ace/title/manifest.json")
			seq.parameter_enabled = true
			seq.parameters = feed
			seq.start_level(0)
			seq.render(seq.grid_bar * 3)
			seq.solo = [stem]
			var sum := 0.0
			for part in 32:
				var frames: PackedVector2Array = seq.render(seq.grid_bar / 16)
				for i in seq.grid_bar / 16:
					sum += frames[i].length_squared()
			energy.append(sum)
		if t.check("the %s sound" % stem, energy[0] > 0.01, "energy %.3f" % energy[0]):
			t.near("rolling is heard with less %s" % stem, 10.0 * log(energy[1] / energy[0]) / log(10.0), Ace.ROLL_DB[stem], 0.3)


func _bot_run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	var bot := Bot.new(game, "skipper", 5)
	bot.start()
	var speeds: Array = []
	var matched := true
	var in_range := true
	for frame in 1500:
		bot.tick(1.0 / 60.0)
		await physics_frame
		if frame % 15 != 0:
			continue
		var values: Dictionary = audio.sample_run_parameters()
		if values.is_empty():
			continue
		speeds.append(float(values.speed))
		matched = matched and is_equal_approx(float(values.speed), game.player.speed_fraction())
		in_range = in_range and values.speed >= 0.0 and values.speed <= 1.0 and values.chain >= 0.0 and values.chain <= 1.0
	t.check("the bot run sampled the feed", speeds.size() > 20, str(speeds.size()))
	t.check("the speed value is the ball's own speed fraction", matched)
	t.check("speed and chain stay in range", in_range)
	var lo: float = speeds.min() if not speeds.is_empty() else 0.0
	var hi: float = speeds.max() if not speeds.is_empty() else 0.0
	t.check("the speed value changes during play", hi - lo > 0.15, "min %.3f max %.3f" % [lo, hi])
	# The same samples move the drum fader.
	var seq := _seq()
	seq.parameters = {"threat": 0.0, "speed": lo}
	var slow := seq.parameter_gain("drums")
	seq.parameters = {"threat": 0.0, "speed": hi}
	var fast := seq.parameter_gain("drums")
	t.check("the drum fader follows the sampled speeds", fast > slow, "slow %.3f fast %.3f" % [slow, fast])
	# The chain value follows the player's combo.
	game.player.chain.combo = 1
	var one: float = audio.sample_run_parameters().get("chain", -1.0)
	game.player.chain.combo = 4
	var four: float = audio.sample_run_parameters().get("chain", -1.0)
	t.eq("a chain of one feeds zero", one, 0.0)
	t.eq("a chain of four feeds one", four, 1.0)
	# The engine passes both through its sampler.
	audio.engine._sample_parameters()
	t.check("the engine keeps speed and chain", audio.engine.parameters.has("speed") and audio.engine.parameters.has("chain"))
	print("MOMENTUM speed min=%.3f max=%.3f samples=%d" % [lo, hi, speeds.size()])
	game.queue_free()
	await process_frame
