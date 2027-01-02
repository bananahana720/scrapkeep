# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
# guards: src/world/table_rules.gd bank
# guards: src/world/table_rules.gd banks
# guards: src/world/table_rules.gd lose
# guards: src/world/park_table.gd _bank
# guards: src/world/park_table.gd _shoot
# guards: src/world/park_table.gd _on_blow
# guards: src/world/park_table.gd _show_cog
# guards: src/world/park_table.gd _show_chain
# guards: src/world/park_table.gd _sign_paint
# guards: src/world/park_table.gd _place_back
# guards: src/world/park_table.gd _leap
# guards: src/world/park_table.gd _show_flock
# guards: src/world/park_table.gd _home_at
# guards: src/world/park_table.gd _lost_at
# guards: src/presentation/audio.gd _on_table_move
# guards: src/presentation/audio.gd _lost_notes
# guards: src/presentation/audio.gd skill_jobs
extends SceneTree

# Bank it or risk it in the chain of a park's table (docs/DESIGN.md, "The park as a table"). The rules alone: a made shot
# banks the pot and the chain starts again with one step, the mode or peak and the moves stay, a small pot can't be
# banked, a blow takes pot and waits. In the park: only a fast ball banks, a thrown machine does not, a blow that hurts
# takes the pot, one that armour stops takes nothing, and cogs hang over the made shots only while there is a pot to bank.
# A dark cog and a cream one have rims of two colours. At the ball a banked pot comes in on one line, a lost one bursts off
# to both sides and clear of the way ahead, and neither is left hanging when the stage ends. The two do not sound alike.
# Under the rails hang as many lamps as the chain has steps, and none without a chain.
# The sign round a shot is shaded and has iron drawn on it: plain paint looked like white boards that nobody finished.
# Evidence limit: whether a player sees the cogs and weighs them is for a drawn run and a player.

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Palette := preload("res://src/core/palette.gd")
const ParkTable := preload("res://src/world/park_table.gd")
const RunClock := preload("res://src/build/run_clock.gd")
const RunState := preload("res://src/core/run_state.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")
const TableRules := preload("res://src/world/table_rules.gd")

const STAGE := 1
const FAST := 30.0
const SLOW := 14.0

var t := T.new("table_bank_test")
var g: Game
# Every chain end or bank the game told: [steps reached, pay, cogs there were right then].
var told: Array = []
# Every word of table_move.
var words: Array[String] = []
# What got past armour of every blow.
var blows: Array[float] = []
var _ok := true


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	seed(5)
	_rules()
	await _in_park()
	quit(t.verdict())


func _rules() -> void:
	var r := TableRules.new(["a", "b", "c", "d", "e"])
	_ok = r.shoot("a")
	r.wreck(10.0)
	_ok = t.check("a small pot can't be banked", r.pot > 0.0 and not r.banks("a") and r.bank("a") == 0.0)
	_ok = t.check("and stays as it was", is_equal_approx(r.pot, TableRules.SHOT_PAY) and r.mult == 1 and r.chain == ["a"])
	r.pot = TableRules.BANK_LEAST - 0.01
	_ok = t.check("just under the least is still too small", not r.banks("a"))
	_ok = r.shoot("b")
	r.pot = TableRules.BANK_LEAST * 2.0 - 0.01
	_ok = t.check("two steps ask for twice as much", not r.banks("a"))
	r.lose()
	r.end()
	_ok = r.shoot("a")
	r.pot = TableRules.BANK_LEAST
	_ok = t.check("the least can be banked", r.banks("a"))
	_ok = r.shoot("b") and r.shoot("c") and r.move("air")
	r.wreck(40.0)
	_ok = t.check("only a made shot banks", r.banks("b") and not r.banks("d") and r.bank("d") == 0.0)
	var owed := r.pot
	var phase_left := r.phase_left_s
	var wrecks := r.wrecks
	r.left_s = 2.0
	var paid := r.bank("b")
	_ok = t.check("a made shot banks the whole pot", owed > TableRules.BANK_LEAST and is_equal_approx(paid, owed) and r.pot == 0.0, "%s of %s" % [paid, owed])
	_ok = t.check("the chain starts again from there with one step", r.mult == 1 and r.chain == ["b"] and r.lit("a") and r.lit("c") and not r.lit("b"))
	_ok = t.check("with its whole time", is_equal_approx(r.left_s, TableRules.LINK_S))
	_ok = t.check("the mode runs on as it was", r.phase == TableRules.MODE and r.phase_left_s == phase_left and r.wrecks == wrecks and r.closed_by == "c")
	_ok = t.check("the moves stay", r.moves == ["air"] and r.steps() == 2)
	_ok = t.check("the same pot is not paid twice", r.bank("b") == 0.0)
	r.wreck(40.0)
	_ok = t.check("the next machine fills the pot by the steps left", is_equal_approx(r.pot, 40.0 * TableRules.STEP_PAY), str(r.pot))

	for _i in TableRules.PEAK_WRECKS:
		r.wreck(10.0)
	phase_left = r.phase_left_s
	_ok = t.check("a bank leaves the peak too", r.phase == TableRules.PEAK and r.bank("b") > 0.0 and r.phase == TableRules.PEAK and r.phase_left_s == phase_left)

	r.wreck(40.0)
	_ok = r.shoot("d")
	var at_risk := r.pot + r.waits
	var steps := r.steps()
	var chain := r.chain.duplicate()
	_ok = t.check("there is a pot and a wait to lose", r.pot > 0.0 and r.waits > 0.0)
	var lost := r.lose()
	_ok = t.check("a blow takes pot and waits", is_equal_approx(lost, at_risk) and r.pot == 0.0 and r.waits == 0.0, "%s of %s" % [lost, at_risk])
	_ok = t.check("and leaves steps, shots, moves and phase", r.steps() == steps and r.chain == chain and r.moves == ["air"] and r.phase == TableRules.PEAK)
	_ok = t.check("nothing is left to bank or to pay", not r.banks("b") and r.end() == 0.0)


func _in_park() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	var _a: Variant = g.flow.call(&"press_start")
	_a = g.flow.call(&"choose_class", 0)
	await physics_frame
	var _in: Variant = g.flow.call(&"enter_stage", STAGE, Vector3.ZERO, true)
	for _i in 5:
		await physics_frame
	var table := _table()
	if not t.check("the park has a table", table != null):
		g.free()
		return
	await _signs(table)
	await _lamps(table)
	var _e: Variant = g.events.table_chain_ended.connect(func(reached: int, pay: float) -> void: told.append([reached, pay, _cogs_had()]))
	var paid: Array[float] = []
	var _p: Variant = g.events.table_throw_paid.connect(func(pay: float) -> void: paid.append(pay))
	var _b: Variant = g.events.player_blow.connect(func(blow: Dictionary) -> void: blows.append(float(blow.lost)))
	var _m: Variant = g.events.table_move.connect(func(kind: String, _steps: int) -> void: words.append(kind))
	var audio: Node = g.presentation.audio
	var shot := table.shots()[3]
	var other := table.shots()[4]
	var rules := table.rules

	await _roll(shot.at, FAST)
	_ok = t.check("a fast ball makes the shot", rules.chain == [shot.id], str(rules.chain))
	rules.wreck(10.0)
	await _wait(30)
	_ok = t.check("no cog hangs over a pot too small to bank", rules.pot > 0.0 and _hanging(table).is_empty(), str(_hanging(table)))
	await _roll(shot.at, FAST)
	_ok = t.check("nor does a pass bank it", told.is_empty() and rules.mult == 1 and rules.pot > 0.0, str(told))

	_ok = rules.shoot(other.id)
	rules.wreck(20.0)
	await _wait(30)
	var pot := rules.pot
	_ok = t.check("a cog hangs over the made shots and no other", pot >= TableRules.BANK_LEAST and _hanging(table) == [shot.id, other.id], "%s with a pot of %s" % [_hanging(table), pot])
	await _roll(shot.at, SLOW, ParkTable.REACH_M + 1.0)
	var cream := shot.cog.material_override
	var cream_rim := _rim_of(shot)
	rules.pot = TableRules.BANK_LEAST * 1.5
	await _wait(2)
	_ok = t.check("too little for two steps hangs there in another metal", _hanging(table).size() == 2 and shot.cog.material_override != cream)
	_ok = t.check("with a rim of another colour, wider than the cog", _rim_of(shot) != cream_rim and (shot.cog.get_child(0) as MeshInstance3D).scale.x > 1.01, "%s against %s" % [_rim_of(shot), cream_rim])
	rules.pot = pot
	_ok = t.check("a slow ball banks nothing", told.is_empty() and rules.pot == pot, str(told))
	var high: Vector3 = shot.at + Vector3.UP * 3.0
	var before := _cogs_had()
	table.thrown(high + Vector3.LEFT * 10.0, high + Vector3.RIGHT * 10.0)
	_ok = t.eq("nor does it pay for the throw", paid, [])
	_ok = t.check("a thrown machine through a made shot banks nothing", told.is_empty() and rules.pot == pot and rules.mult == 2 and _cogs_had() == before, str(told))

	before = _cogs_had()
	(audio.get(&"cannon_log") as Array).clear()
	_launch(shot.at, FAST)
	for _i in 50:
		if not told.is_empty():
			break
		await physics_frame
	await _wait(12)
	var early := _drawn(table, true)
	var off_line := _off_line(early)
	await _wait(12)
	var late := _drawn(table, true)
	off_line = maxf(off_line, _off_line(late))
	var both := early.keys().filter(func(i: int) -> bool: return late.has(i))
	_ok = t.check("the banked cogs lie on one line into the ball", early.size() >= 3 and late.size() >= 3 and off_line < 1.0, "%d then %d cogs, %.2f m off it" % [early.size(), late.size(), off_line])
	_ok = t.check("and every one gets nearer", both.size() >= 3 and both.all(func(i: int) -> bool: return _gap(late[i]) < _gap(early[i]) - 0.5), str(both.map(func(i: int) -> String: return "%.1f>%.1f" % [_gap(early[i]), _gap(late[i])])))
	var banked := _heard(audio, "cannon_landing")
	await _wait(int((ParkTable.HOME_S + ParkTable.HOME_NEXT_S * ParkTable.FLOCK) * Engine.physics_ticks_per_second))
	_ok = t.eq("and all are gone when they are in", _leaping(table), 0)
	var due := int(round(pot * float((g.flow.call(&"stage_def") as Dictionary).get("kill_scrap", 1.0))))
	if t.check("a fast ball through it banks, once", told.size() == 1, str(told)):
		_ok = t.check("for the steps reached and the whole pot", told[0][0] == 2 and is_equal_approx(told[0][1], pot), "%s for %s" % [told, pot])
		_ok = t.eq("and that many cogs come out", int(told[0][2]) - before, due)
	_ok = t.check("the chain goes on from that shot", rules.mult == 1 and rules.chain == [shot.id] and rules.pot == 0.0)
	await _wait(30)
	_ok = t.check("the cogs go with the pot", _hanging(table).is_empty(), str(_hanging(table)))

	# A blow that armour stops.
	_ok = rules.shoot(other.id)
	rules.wreck(20.0)
	await _wait(30)
	pot = rules.pot
	var run: RunState = g.ctx.run
	var armoured: bool = run.armor_mode
	var deflect: Callable = run.deflect_hook
	run.armor_mode = true
	run.deflect_hook = func(_source: String) -> bool: return true
	run.damage(5.0, "test")
	run.armor_mode = armoured
	run.deflect_hook = deflect
	await _wait(30)
	_ok = t.eq("armour stops the blow whole", blows, [0.0])
	_ok = t.eq("and no cog leaps off the ball", _leaping(table), 0)
	_ok = t.check("so it takes nothing, and the cogs hang on", rules.pot == pot and rules.mult == 2 and _hanging(table).size() == 2, "pot %s of %s, %s" % [rules.pot, pot, _hanging(table)])

	# A blow that hurts.
	_ok = rules.shoot(table.shots()[0].id)
	blows.clear()
	# It rolls on the way the camera looks, slowly enough that a cog sent ahead would stay ahead of it.
	var ahead: Vector3 = g.ctx.heading().slide(Vector3.UP).normalized()
	g.player.reset_to(g.player.ball_position(), ahead * 8.0)
	await _wait(2)
	var phase := rules.phase
	var left := rules.phase_left_s
	var chain := rules.chain.duplicate()
	words.clear()
	(audio.get(&"cannon_log") as Array).clear()
	run.damage(5.0, "test")
	_ok = t.check("the next blow hurts", blows.size() == 1 and blows[0] > 0.0, str(blows))
	_ok = t.check("it takes the pot and what waits", rules.pot == 0.0 and rules.waits == 0.0, "%s and %s" % [rules.pot, rules.waits])
	_ok = t.check("and leaves the steps and the mode", rules.mult == 3 and rules.chain == chain and phase == TableRules.MODE and rules.phase == phase and rules.phase_left_s == left)
	_ok = t.eq("a pot that a blow takes is told as lost", words, [TableRules.LOST])
	var lost := _heard(audio, "cannon_lost")
	var jobs: Array = audio.call(&"skill_jobs", "cannon")
	_ok = t.check("banked is a chord, lost comes down note after note", not banked.is_empty() and not lost.is_empty() and banked.chord and not lost.chord and lost.notes[0] > lost.notes[-1], "%s, %s" % [banked, lost])
	_ok = t.check("and both are made in time", not banked.is_empty() and not lost.is_empty() and jobs.has(["chimes", lost.notes, lost.chord]) and jobs.has(["chimes", banked.notes, banked.chord]), str(jobs))
	await _wait(5)
	_ok = t.eq("the cogs burst off the ball", _leaping(table, 8.0), ParkTable.FLOCK)
	early = _drawn(table)
	var from := _ways(early, ahead)
	await _wait(15)
	late = _drawn(table)
	var to := _ways(late, ahead)
	_ok = t.check("every one gets farther", late.size() == ParkTable.FLOCK and early.keys().all(func(i: int) -> bool: return late.has(i) and _gap(late[i]) > _gap(early[i]) + 0.5), str(late.keys().map(func(i: int) -> String: return "%.1f" % _gap(late[i]))))
	var degrees := (from.values() + to.values()).map(func(a: float) -> int: return roundi(rad_to_deg(a)))
	_ok = t.check("to both sides, none within 45 degrees of straight ahead", degrees.any(func(a: int) -> bool: return a > 0) and degrees.any(func(a: int) -> bool: return a < 0) and degrees.all(func(a: int) -> bool: return absi(a) > 45), str(degrees))
	# The cogs take a moment to fall: a whole second is more than enough at any tick rate.
	await _wait(Engine.physics_ticks_per_second)
	_ok = t.check("the cogs have fallen", _hanging(table).is_empty(), str(_hanging(table)))
	_ok = t.eq("and those that burst off are gone", _leaping(table), 0)
	blows.clear()
	words.clear()
	_ok = rules.move("air")
	run.damage(5.0, "test")
	_ok = t.eq("a hit that takes only moves is not told as lost", words, [""])
	await _wait(5)
	_ok = t.check("a blow on an empty pot throws none off", blows.size() == 1 and blows[0] > 0.0 and _leaping(table) == 0, "%s, %d leaping" % [blows, _leaping(table)])
	rules.wreck(20.0)
	await _wait(30)
	_ok = t.check("a new pot hangs them up again", _hanging(table).size() == 3, "%s with a pot of %s" % [_hanging(table), rules.pot])

	# Most parks count no moves. A blow takes the pot there too.
	ChallengeDials.set_overrides({"park.moves": 0.0})
	_in = g.flow.call(&"enter_stage", STAGE, Vector3.ZERO, true)
	for _i in 5:
		await physics_frame
	rules = _table().rules
	_ok = rules.shoot(shot.id) and rules.shoot(other.id)
	rules.wreck(20.0)
	pot = rules.pot
	run.damage(5.0, "test")
	_ok = t.check("a blow takes the pot where no moves count", pot > 0.0 and rules.pot == 0.0, str(rules.pot))

	# The band asks for this at the end of a peak.
	high = _table().shots()[0].at + Vector3.UP * 3.0
	before = _cogs_had()
	_table().thrown(high + Vector3.LEFT * 10.0, high + Vector3.RIGHT * 10.0)
	_ok = t.check("a machine thrown through an open shot pays at once and tells it", paid == [rules.thrown_pay()] and _cogs_had() > before, "%s, cogs %d to %d" % [paid, before, _cogs_had()])

	# A run without scrap pays nothing, so nobody is told that it did.
	var clock: RunClock = (g.ctx.build as Node).get(&"clock")
	clock.modifiers[RunClock.SCRAPLESS] = true
	paid.clear()
	told.clear()
	high = _table().shots()[2].at + Vector3.UP * 3.0
	rules.pot = 20.0
	_table().thrown(high + Vector3.LEFT * 10.0, high + Vector3.RIGHT * 10.0)
	rules.phase = TableRules.NONE
	rules.left_s = 0.01
	await _wait(5)
	_ok = t.check("without scrap a throw and the end of a chain tell no pay", paid == [0.0] and told.size() == 1 and told[0][1] == 0.0, "%s, %s" % [paid, told])
	clock.modifiers.erase(RunClock.SCRAPLESS)

	# The stage ends while the cog of a lost pot is still in the air.
	_ok = rules.shoot(shot.id) and rules.shoot(other.id)
	rules.wreck(20.0)
	await _wait(30)
	run.damage(5.0, "test")
	await _wait(5)
	table = _table()
	var flew := _leaping(table)
	run.damage(RunState.SCRIPTED_KILL, "test")
	await _wait(5)
	_ok = t.check("none is left drawn when the stage ends", flew == ParkTable.FLOCK and not bool(g.flow.call(&"in_stage")) and _leaping(table) == 0, "%d, then %d in %s" % [flew, _leaping(table), g.flow.call(&"state_name")])
	g.free()


func _signs(table: ParkTable) -> void:
	var open: Array[ParkTable.Shot] = table.shots().duplicate()
	var wrong := _signs_wrong(open, Palette.LEDGER_CREAM)
	_ok = t.check("the globes and boards of every open shot are cream, shaded and banded with iron", open.size() > 1 and wrong.is_empty(), "%d shots, wrong: %s" % [open.size(), wrong])
	var made: ParkTable.Shot = open.pop_front()
	var globe := _paint_of(made, 1)
	var board := _paint_of(made, 3)
	_ok = table.rules.shoot(made.id)
	await _wait(Engine.physics_ticks_per_second)
	wrong = _signs_wrong([made], Palette.ARC)
	_ok = t.check("those of a made shot turn teal", wrong.is_empty(), "wrong: %s" % [wrong])
	_ok = t.check("the pictures have iron and light", [globe, board].all(func(paint: StandardMaterial3D) -> bool: return _shades(paint.albedo_texture) == Vector2(ParkTable.SIGN_IRON, 1.0)))
	_ok = t.check("and a board is closed all round", _faces(made.rails[0]) == 6)
	_ok = t.check("and keep their pictures", globe.albedo_texture != null and _paint_of(made, 1).albedo_texture == globe.albedo_texture and _paint_of(made, 3).albedo_texture == board.albedo_texture)
	_ok = t.check("and its posts are down", made.targets.all(func(target: Node3D) -> bool: return is_equal_approx(target.position.y, -ParkTable.DROP_M)))
	wrong = _signs_wrong(open, Palette.LEDGER_CREAM)
	_ok = t.check("the other shots stay as they were", wrong.is_empty(), "wrong: %s" % [wrong])
	var _pay := table.rules.end()
	await _wait(Engine.physics_ticks_per_second)


# The globe (1) or the board (3) of a shot's first post.
func _paint_of(shot: ParkTable.Shot, part: int) -> StandardMaterial3D:
	return (shot.targets[0].get_child(part) as MeshInstance3D).material_override as StandardMaterial3D


# The darkest and the brightest spot of a picture, to a hundredth.
func _shades(picture: Texture2D) -> Vector2:
	var image := picture.get_image()
	var out := Vector2(1.0, 0.0)
	for y in image.get_height():
		for x in image.get_width():
			var value := snappedf(image.get_pixel(x, y).v, 0.01)
			out = Vector2(minf(out.x, value), maxf(out.y, value))
	return out


func _faces(view: MeshInstance3D) -> int:
	var ways := {}
	var normals: PackedVector3Array = view.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	for normal in normals:
		ways[normal.round()] = true
	return ways.size()


# The shots with a globe or a board that is not shaded, has no picture, does not glow by that picture or has another colour.
func _signs_wrong(shots: Array[ParkTable.Shot], want: Color) -> Array[String]:
	var wrong: Array[String] = []
	for shot: ParkTable.Shot in shots:
		if shot.targets.is_empty():
			wrong.append(shot.id + ": no posts")
		for target: Node3D in shot.targets:
			for part: int in [1, 3]:
				var paint := (target.get_child(part) as MeshInstance3D).material_override as StandardMaterial3D
				var said := "%s, part %d" % [shot.id, part]
				if said in wrong:
					continue
				if paint == null or paint.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or paint.albedo_texture == null \
						or not paint.emission_enabled or paint.emission_texture != paint.albedo_texture or not paint.albedo_color.is_equal_approx(want):
					wrong.append(said)
	return wrong


# A dark lamp is one too many: it hangs before the way ahead.
func _lamps(table: ParkTable) -> void:
	var rails := 0
	for shot: ParkTable.Shot in table.shots():
		rails += shot.rails.size()
	_ok = t.check("no lamp hangs under a rail without a chain", rails > 0 and _lamps_wrong(table, 0).is_empty(), "%d rails, wrong at %s" % [rails, _lamps_wrong(table, 0)])
	_ok = table.rules.shoot(table.shots()[0].id)
	await _wait(2)
	_ok = t.check("after one made shot one hangs under every rail", _lamps_wrong(table, 1).is_empty(), "wrong at %s" % [_lamps_wrong(table, 1)])
	var _pay := table.rules.end()
	await _wait(2)
	_ok = t.check("and none once the chain has ended", _lamps_wrong(table, 0).is_empty(), "wrong at %s" % [_lamps_wrong(table, 0)])


# The shots with a rail that has another number of visible lamps, and that number.
func _lamps_wrong(table: ParkTable, want: int) -> Array[String]:
	var wrong: Array[String] = []
	for shot: ParkTable.Shot in table.shots():
		for rail in shot.rails.size():
			var row: Array[MeshInstance3D] = shot.steps.slice(rail * TableRules.MOST, (rail + 1) * TableRules.MOST)
			var seen := row.filter(func(lamp: MeshInstance3D) -> bool: return lamp.visible).size()
			if row.size() != TableRules.MOST or seen != want:
				wrong.append("%s: %d" % [shot.id, seen])
	return wrong


# Rolls the ball from the left across the middle of a shot.
func _roll(at: Vector3, mps: float, back := 13.0) -> void:
	_launch(at, mps, back)
	await _wait(50)


func _launch(at: Vector3, mps: float, back := 13.0) -> void:
	var from := at + Vector3.LEFT * back
	from.y = float(g.world.get(&"terrain").call(&"height", from.x, from.z)) + 1.2
	g.player.reset_to(from, Vector3.RIGHT * mps)


func _wait(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _hanging(table: ParkTable) -> Array:
	return table.shots().filter(func(s: ParkTable.Shot) -> bool: return s.cog != null and s.cog.visible).map(func(s: ParkTable.Shot) -> String: return s.id)


# The colour of the plate behind the cog of a shot.
func _rim_of(shot: ParkTable.Shot) -> Color:
	return ((shot.cog.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D).albedo_color


# Where the cogs at the ball are drawn, by their place in the flock. A run without a picture keeps no transform of a
# MultiMesh, so the table is asked where it puts each one, on its way home or lost.
func _drawn(table: ParkTable, home := false) -> Dictionary:
	var out := {}
	for node: Node in table.get_children():
		var view := node as MultiMeshInstance3D
		if view == null or not view.visible:
			continue
		var box := view.multimesh.mesh.get_aabb()
		for i in view.multimesh.instance_count:
			var place: Transform3D = table.call(&"_home_at", i, box) if home else table.call(&"_lost_at", i)
			if place.basis.get_scale().x > 0.05:
				out[i] = place.origin
	return out


func _gap(at: Vector3) -> float:
	return at.distance_to(g.player.shown_position())


func _leaping(table: ParkTable, within_m := INF) -> int:
	return _drawn(table).values().filter(func(at: Vector3) -> bool: return _gap(at) <= within_m).size()


# The farthest any of them, or the ball, lies off the line through the first and the last.
func _off_line(cogs: Dictionary) -> float:
	if cogs.size() < 2:
		return INF
	var at: Array = cogs.values()
	var first: Vector3 = at[0]
	var along: Vector3 = (at[-1] as Vector3 - first).normalized()
	at.append(g.player.shown_position())
	return at.reduce(func(most: float, p: Vector3) -> float: return maxf(most, (p - first).cross(along).length()), 0.0)


# The angle of each from straight ahead of the ball, on the level; the sign is the side.
func _ways(cogs: Dictionary, ahead: Vector3) -> Dictionary:
	var out := {}
	for i: int in cogs:
		out[i] = ahead.signed_angle_to((cogs[i] as Vector3 - g.player.shown_position()).slide(Vector3.UP), Vector3.UP)
	return out


# The last cue of a kind in the cannon's log, or nothing.
func _heard(audio: Node, kind: String) -> Dictionary:
	var rows: Array = (audio.get(&"cannon_log") as Array).filter(func(row: Dictionary) -> bool: return row.kind == kind)
	return rows.back() if not rows.is_empty() else {}


# Cogs taken, cogs lying and cogs still to come out: the field lets only so many fall in one step.
func _cogs_had() -> int:
	var field: Object = g.ctx.build.get(&"scrap")
	var lying: Dictionary = field.get(&"_cogs")
	var out: int = g.ctx.run.get(&"cogs")
	for item: Variant in lying:
		out += int(lying[item])
	for queue: StringName in [&"_to_fall", &"_to_burst"]:
		var waiting: Array = field.get(queue)
		for piece: Object in waiting:
			out += int(piece.get(&"cogs"))
	return out


func _table() -> ParkTable:
	for child: Node in g.world.get_children():
		if child is ParkTable and not child.is_queued_for_deletion():
			return child
	return null
