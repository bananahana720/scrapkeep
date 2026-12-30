extends SceneTree

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")
const Handmade := preload("res://src/core/handmade.gd")
const BallDents := preload("res://src/presentation/ball_dents.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const ChainTune := preload("res://src/presentation/chain_tune.gd")
const ChainReel := preload("res://src/ui/instruments/chain_reel.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")

# The handmade touches (src/core/handmade.gd):
#   a  a hard knock leaves a dent where it landed, a soft one none, a slanting one a scrape along its way
#   b  a hit beside an old dent makes that one larger; a full shell keeps the worst; a broken save is read as whole paint
#   c  the dents outlive a save and go with the run
#   d  every link after the first plays the next note of the pilot's tune, and the cashed chain is answered with the rest
#   e  the answer stays away while a warning sounds
#   f  the reel shows the links, its shutter the time left; off, all three are as before

var t := T.new("handmade_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rows()
	_tunes()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 40:
		await physics_frame
	await _dents()
	await _chain()
	_reel()
	Handmade.reset_for_tests()
	_game.free()
	quit(t.verdict())


func _rows() -> void:
	var one := BallDents.with([], Vector3.RIGHT, 0.2, Vector3.UP, 0.3)
	var near := BallDents.with(one, Vector3(1.0, 0.2, 0.0).normalized(), 0.15, Vector3.ZERO, 0.0)
	t.check("b a hit beside a dent makes it larger", near.size() == 1 and near[0][3] > 0.2 and near[0][7] == 0.3, "%s" % [near])
	t.check("b the dents before are not touched", is_equal_approx(one[0][3], 0.2), "%s" % [one])
	var full := []
	for i in BallDents.MOST:
		var y := 1.0 - (i + 0.5) / BallDents.MOST * 2.0
		full = BallDents.with(full, Vector3(cos(i * 2.4) * sqrt(1.0 - y * y), y, sin(i * 2.4) * sqrt(1.0 - y * y)), 0.15 + i * 0.01, Vector3.ZERO, 0.0)
	t.eq("b twelve hits all round are twelve dents", full.size(), BallDents.MOST)
	# As far from every dent as the shell allows.
	var free := Vector3.UP
	for i in 400:
		var y := 1.0 - (i + 0.5) / 400.0 * 2.0
		var at := Vector3(cos(i * 2.39996) * sqrt(1.0 - y * y), y, sin(i * 2.39996) * sqrt(1.0 - y * y))
		if _gap(full, at) > _gap(full, free):
			free = at
	t.check("b there is whole paint left between them", _gap(full, free) > BallDents.NEAR, "%.2f" % _gap(full, free))
	t.eq("b a full shell takes no smaller dent", BallDents.with(full, free, 0.1, Vector3.ZERO, 0.0), full)
	var worse := BallDents.with(full, free, 0.3, Vector3.ZERO, 0.0)
	t.check("b a larger one takes the place of the smallest", worse.size() == BallDents.MOST and is_equal_approx(worse[0][3], 0.3), "%s" % [worse[0]])
	for broken in [null, "x", [[1, 2]], [[0, 0, 1, "a", 0, 0, 0, 0]], [[NAN, 0, 1, 0.2, 0, 0, 0, 0]]]:
		t.eq("b a broken save %s is whole paint" % [broken], BallDents.kept(broken), [])
	var back := BallDents.kept(JSON.parse_string(JSON.stringify(full)))
	t.check("c a save gives the same dents back", back.size() == BallDents.MOST and range(back.size()).all(func(i): return range(8).all(func(k): return absf(back[i][k] - full[i][k]) < 0.0001)), "%s" % [back])
	t.check("the paint is off in a dent and whole beside it", BallDents.worn_at(one, Vector3.RIGHT) == 1.0 and BallDents.worn_at(one, Vector3.LEFT) == 0.0, "")


func _gap(rows: Array, at: Vector3) -> float:
	return rows.map(func(row): return at.distance_to(Vector3(row[0], row[1], row[2]))).min()


func _tunes() -> void:
	for motif in Harmony.CLASS_MOTIFS:
		var cells: Array = Harmony.motif(motif)["cells"]
		var want: Array = cells.map(func(cell): return posmod(int(cell[1]), 12))
		var got: Array = range(2, 2 + cells.size()).map(func(links): return posmod(ChainTune.note(motif, links), 12))
		t.eq("d %s: the links are the tune" % motif, got, want)
		t.eq("d %s: one link says nothing" % motif, [ChainTune.note(motif, 1), ChainTune.answer(motif, 1)], [-1, []])
		var rest: Array = ChainTune.answer(motif, 3).map(func(cell): return posmod(int(cell[1]), 12))
		t.eq("d %s: after two notes the band has the rest" % motif, rest, want.slice(2))
		for links in range(2, 13):
			var midi := ChainTune.note(motif, links)
			t.check("d %s: note %d is made ahead and in reach of a saxophone" % [motif, links], midi in ChainTune.notes(motif) and midi >= ChainTune.FLOOR and midi <= ChainTune.CEILING, "midi %d" % midi)


func _dents() -> void:
	var dents: BallDents = _game.presentation.get_node("BallDents")
	var shell := HeroAssets.rolling_shell(_game.player)
	t.check("the pilot sits in a rolling shell", shell != null, "")
	if shell == null:
		return
	_game.events.bumped.emit(Vector3.ZERO, Vector3.LEFT, BallDents.FROM_SPEED - 1.0)
	t.eq("a a soft knock leaves nothing", dents.marks().size(), 0)
	_game.events.bumped.emit(Vector3.ZERO, Vector3.LEFT, 30.0)
	var rows := dents.marks()
	t.eq("a a hard one leaves one dent", rows.size(), 1)
	if rows.size() == 1:
		var there := shell.global_basis.orthonormalized() * Vector3(rows[0][0], rows[0][1], rows[0][2])
		t.check("a it lies where the wall was", there.distance_to(Vector3.RIGHT) < 0.01, "at %s" % there)
	t.eq("a the shell draws it", _drawn(shell), [1])
	Handmade.dents = false
	_game.get_tree().call_group(Handmade.FOLLOWERS, "handmade_changed")
	t.eq("f switched off it draws none", _drawn(shell), [0])
	Handmade.dents = true
	_game.events.heft_class_changed.emit(1, 1.0)
	t.eq("f and again when it is on", _drawn(shell), [1])
	t.eq("c the run keeps it", _game.run.extra[BallDents.KEY].size(), 1)
	_game.events.player_blow.emit(_blow(_game.run.max_hp * 0.2, Vector3.BACK))
	t.eq("a a blow that got through leaves one too", dents.marks().size(), 2)
	_game.events.player_blow.emit(_blow(0.0, Vector3.LEFT))
	t.eq("a one that armour stopped leaves none", dents.marks().size(), 2)
	await process_frame


func _blow(hull: float, side: Vector3) -> Dictionary:
	var from: Vector3 = _game.player.shown_position() + side * 4.0
	return {"amount": 20.0, "lost": hull, "hull": hull, "armoured": 20.0 - hull, "source": "cutter", "from": from, "side": from, "attack": "",
		"by": null, "marked": false, "shove": Vector3.ZERO, "frame": 0}


func _drawn(shell: Node3D) -> Array:
	var seen := {}
	for view: MeshInstance3D in shell.find_children("*", "MeshInstance3D", true, false) + ([shell] if shell is MeshInstance3D else []):
		for i in view.get_surface_override_material_count():
			var mat := view.get_active_material(i) as ShaderMaterial
			var count = mat.get_shader_parameter("dent_count") if mat != null else null
			if count != null:
				seen[int(count)] = true
	return seen.keys()


func _chain() -> void:
	var audio = _game.presentation.audio
	audio.bake_now()
	var player = _game.player
	var motif := String(player.class_def.motif)
	for links in range(1, 5):
		player.chain.links = links
		var cues := await _cues(audio, "chain_link", "")
		var solo := cues.filter(func(cue): return cue[1].begins_with(SfxBank.GRID_NOTE))
		if links == 1:
			t.check("d the first bite plays no tune", solo.is_empty(), "%s" % [cues])
			continue
		t.check("d link %d plays the next note" % links, solo.size() == 1 and solo[0][1] == SfxBank.grid_note_id(ChainTune.SOLO, ChainTune.note(motif, links)), "%s" % [cues])
		var bite := cues.filter(func(cue): return cue[1] == "line_bite")
		var up := 12.0 * log(float(bite[0][4]) / Harmony.ratio(audio.live_key())) / log(2.0) if bite.size() == 1 else NAN
		t.check("d the bite strikes the same note", bite.size() == 1 and posmod(roundi(SfxBank.BITE_MIDI + up) - ChainTune.note(motif, links), 12) == 0, "%.2f" % up)
	player.chain.links = 0
	player.chain.finished.append({"links": 3, "pivots": 0, "combo": 3, "paid": true, "cause": "paid"})
	t.check("d the band plays", audio.sound_ready and audio.engine.mode == audio.MusicEngine.PLAY, "mode %d" % audio.engine.mode)
	t.eq("e no answer beside a warning", audio.answer_chain(3, true), [])
	var from: int = audio.engine.clock
	var answer := (await _cues(audio, "chain_end", "paid")).filter(func(cue): return cue[1].begins_with(SfxBank.GRID_NOTE + ChainTune.SOLO))
	t.eq("d the cashed chain is answered with the rest", answer.size(), ChainTune.answer(motif, 3).size())
	if answer.size() > 0:
		t.check("d not before the slam is over", answer[0][3] >= from + ceili(audio.CHAIN_ANSWER_AFTER_S * Harmony.RATE), "%d after %d" % [answer[0][3], from])
	t.check("e an answer is due", audio.answer_due(), "")
	audio.play("boss_attack_telegraphed", 0.0, 1.0, "SFX", "boss_telegraph", 3)
	t.check("e a warning that comes later takes its place", not audio.answer_due(), "")
	t.eq("e nor is there one soon after it", (await _cues(audio, "chain_end", "paid", 1.0)).size(), 0)
	Handmade.tune = false
	t.eq("f switched off a cashed chain is silent", (await _cues(audio, "chain_end", "paid")).size(), 0)
	Handmade.tune = true


# What one word of the chain plays, long enough after the last one that nothing is held back.
func _cues(audio, state: String, cause: String, after := 1.8) -> Array:
	var until: float = audio.clock + after
	while audio.clock < until:
		await physics_frame
	audio.cue_log.clear()
	_game.events.line_state_changed.emit(state, null, Vector3.ZERO, cause)
	return audio.cue_log.filter(func(cue): return cue[0] == "line_state_changed")


func _reel() -> void:
	t.eq("f the eye's quarters", [1, 2, 3, 4, 6, 8, 20].map(ChainReel.rung), [0, 1, 1, 2, 3, 4, 4])
	var chain = _game.player.chain
	chain.reset()
	chain.link(true, false)
	t.eq("f all the time while the line holds", chain.time_left(), 1.0)
	chain.let_go()
	chain.tick(chain.GRACE * 0.5, false, false)
	t.check("f half of it later", is_equal_approx(chain.time_left(), 0.5), "%.2f" % chain.time_left())
	chain.reset()
	chain.link(true, false)
	chain.pay()
	t.check("f a paid chain is cashed in", chain.cashed_in(), "")
	chain.link(true, false)
	chain.clear_active()
	t.check("f one that was taken away is not, though the one before it was", not chain.cashed_in(), "")
	chain.reset()
	var counter = _game.hud.chain_counter
	var reel: ChainReel = counter.get_child(0)
	counter.step(0.016, 3, 0.5)
	t.check("f the reel stands for the old count", reel.visible and is_equal_approx(reel.shut(), 0.5) and counter.drawn_words() == PackedStringArray(["×3"]), "")
	Handmade.reel = false
	counter.step(0.016, 3, 0.5)
	t.check("f and gives way to it", not reel.visible, "")
	Handmade.reel = true
	counter.reset()
	Handmade.reel = false
	t.check("f the key turns all three on when one is off", Handmade.turn() and Handmade.dents and Handmade.reel and Handmade.tune, "")
	t.check("f and off when all are on", not Handmade.turn() and not Handmade.dents and not Handmade.reel and not Handmade.tune, "")
