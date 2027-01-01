extends SceneTree
# PLANT --plant-wrong-line -> [P5 phase two: roll over the valves]
# PLANT --plant-line-in-the-way -> [P5 and it covers neither the ball nor the way ahead of it]
# PLANT --plant-no-start -> [P5 the round begins with its line, once]
# PLANT --plant-hasty-line -> [P5 one who keeps hitting never reads one]
# PLANT --plant-lure-only -> [P6 while he is open the one marker is on him and says to ram him]
# PLANT --plant-cockpit-mark -> [P6 phase one: the one marker is on the hanging load]

const BallLooks := preload("res://src/presentation/ball_looks.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const BossSpot := preload("res://src/ui/boss_spot.gd")
const BuildRead := preload("res://src/ui/build_read.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")
const Intent := preload("res://src/movement/intent.gd")
const Objectives := preload("res://src/core/objectives.gd")
const Panels := preload("res://src/build/panels.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const Load := preload("res://src/boss/crane_load.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const T := preload("res://tests/support/t.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

# Unit 20, the phase read and the panel read (world 1 plan, 23 Oct):
#   P1  a plate bound without phases counts nothing and keeps its size, so a stage
#       Warden's plate is unchanged;
#   P2  a three-phase fight counts three parts of the machine (live, ahead, ahead) and
#       the plate keeps its size; the first phase lighting at the fight's start is no crack;
#   P3  each turn cracks the spent part for CRACK_SECONDS of stepped time, then it rests
#       cracked; the last phase reads spent, spent, live;
#   P4  in the real Slag Bowl the HUD binds Brindle's own FightPhases: the plate follows
#       jump_to_phase with a crack, and at 1280x720 and 1920x1080 it sits top-centre inside
#       the top band, clear of the objective plate under it;
#   P5  each phase has its own row, and its line names the one move that hurts him there: swing a load
#       into the furnace, roll over a valve, lure him into the wall and ram him, ram the scooter. The line is
#       written once as the phase begins and not again while the player gets on; one who then gains nothing for STUCK_S reads
#       it once more, never while a mark warns; each phase begins anew. An open cockpit (a stagger, or a
#       stun after a crash) changes neither the row, its glyph nor a step;
#   P6  the markers point at the thing the line names and at nothing else: the hanging load and no load
#       that does not hang, a valve that still stands, the scooter, and nothing while he is to be lured, himself while he stands open;
#       the one in view wears the one disc that says "hit this"; out of view only his own head is at the edge;
#   P7  a thing behind a wall or Brindle's wreck keeps a faint disc; a comic panel over a thing takes no mark;
#   R1  the pause build read with all twelve panels held (a long list) sits on screen, left of
#       the pause column and clear of it, from 1280x720 through 2560x1440, and so does the empty read;
#       on a short screen the turning view shrinks (to VIEW_MIN at least) and the read stays on screen.
#   R2  the read's turning view wears the pilot's own shell, not the grey stand-in sphere (W1-46).
# The plate's clock is stepped by hand, never read from the wall.

const SIZES := [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080), Vector2(2560, 1440)]
# A short screen the twelve-panel list cannot fit at full view height, so the view shrinks.
# Sized for PR-20's KEEPER 9-patch padding (BuildRead.layout 542px at VIEW_MIN + 24px margins).
const SHORT := Vector2(1280.0, 590.0)
const TAG_SEEDS := [203, 1, 7, 31, 99, 4242]

var _t := T.new("hud_phase_read_test")
var _game
var _started := false


class FakeWarden extends Node3D:
	func fight() -> String:
		return "posture"

	func is_dead() -> bool:
		return false

	func chunks_left() -> int:
		return BossPosture.CHUNKS

	func chunk_cracked() -> bool:
		return false

	func staggered() -> bool:
		return false

	func posture() -> float:
		return 40.0

	func stagger_left() -> float:
		return 0.0


class FakePhases extends RefCounted:
	var phase := 0
	var phases := 3


func _initialize() -> void:
	_unit_checks()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null or _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	await _arena_checks()
	await _pause_checks()
	await _late_phase_rows()
	_game.free()
	quit(_t.verdict())


func _unit_checks() -> void:
	var warden := FakeWarden.new()
	root.add_child(warden)
	var plate := BossPlate.new()
	plate.set_process(false)
	plate.bind(warden)
	_t.check("P1 no phases: nothing counted, plate size unchanged", plate.phase_pips().is_empty() and plate.size == plate.rest_size(), "%s %s" % [plate.phase_pips(), plate.size])
	var phases := FakePhases.new()
	plate.bind(warden, phases)
	_t.eq("P2 phase 0 before the fight: nothing lit", plate.phase_pips(), ["ahead", "ahead", "ahead"])
	_t.eq("P2 the plate keeps its size", plate.size, plate.rest_size())
	phases.phase = 1
	plate.advance(0.016)
	_t.eq("P2 phase one lit", plate.phase_pips(), ["live", "ahead", "ahead"])
	_t.check("P2 the fight's opening phase is no crack", plate.turn_age() < 0.0, "turn age %s" % plate.turn_age())
	phases.phase = 2
	plate.advance(0.016)
	_t.eq("P3 turn to two: spent, live, ahead", plate.phase_pips(), ["spent", "live", "ahead"])
	_t.check("P3 the crack starts at the turn", plate.turn_age() >= 0.0 and plate.turn_age() < 0.05, "turn age %s" % plate.turn_age())
	plate.advance(0.1)
	for i in int(ceil(BossPlate.CRACK_SECONDS / 0.1)) + 1:
		plate.advance(0.1)
	_t.check("P3 the crack ends after CRACK_SECONDS", plate.turn_age() < 0.0, "turn age %s" % plate.turn_age())
	phases.phase = 3
	plate.advance(0.016)
	_t.eq("P3 the last phase: spent, spent, live", plate.phase_pips(), ["spent", "spent", "live"])
	plate.unbind()
	_t.check("P3 unbound: nothing counted, size back", plate.phase_pips().is_empty() and plate.size == BossPlate.SIZE, str(plate.size))
	plate.free()
	warden.free()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _arena_checks() -> void:
	Harness.install(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	_game.run.set_max_hp(99999.0)
	_game.flow.enter_stage(StageDefs.last_of(1), Vector3(0.0, 0.0, 16.0), false)
	_game.flow._finish_stage()
	await _frames(3)
	var hud = _game.hud
	var plate = hud.boss_plate
	if not _t.check("P4 the Slag Bowl puts the boss plate up", plate != null and plate.active(), str(plate)):
		return
	plate.set_process(false)
	var boss = _game.boss
	_t.check("P4 the plate reads Brindle's own phases", plate._phases == boss._phases and plate.phase_count() == 3, "%s" % plate.phase_count())
	_t.eq("P4 phase one lit, no crack", [plate.phase_pips(), plate.turn_age() < 0.0], [["live", "ahead", "ahead"], true])
	var load_row := _row("shoot_magnets", "Swing loads into the furnace")
	var _swing := _t.eq("P5 phase one: swing a load", [_plate_row()[0], _plate_row()[3]], [load_row[0], load_row[3]])
	_t.eq("P6 phase one: with no load on a crane there is no marker", [boss.works.loads.all(func(l): return l.is_dead()), _marks()], [true, [[], "", ""]])
	await _stuck_line(boss, "Swing loads into the furnace")
	boss.works.lift(0, _game.player.shown_position(), _game.run)
	for i in 4 * Engine.physics_ticks_per_second:
		if not boss.works.loads[0].is_dead():
			break
		await physics_frame
	# The marker is on the nearer one where two hang.
	var other: Load = boss.works.loads[1]
	other.retire()
	_t.check("P6 (premise) a load hangs", not boss.works.loads[0].is_dead())
	_t.check("P6 phase one: the one marker is on the hanging load", _marks_only(boss.works.loads[0]), str(_marks()))
	boss._posture.staggered = true
	_t.eq("P5 a stagger in phase one keeps the row and its glyph", [boss.staggered(), _plate_row()], [true, _row("shoot_magnets", "Swing loads into the furnace")])
	_t.check("P6 and the marker stays on the load", _marks_only(boss.works.loads[0]), str(_marks()))
	_game.hud._process(0.0)
	_t.eq("P5 the row has no second step", [_game.hud.objective_reading()["step"], _game.hud._objective.step], [0, 0])
	boss._posture.staggered = false
	boss.jump_to_phase(2)
	_t.eq("P5 phase two: roll over the valves", _plate_row(), _row("slam_caps", "Roll over the valves"))
	var valve: Node3D = boss.works.nearest(_game.player.shown_position(), 2)
	_t.check("P6 phase two: the one marker is on a valve that stands", valve in boss.works.vents and valve.visible and _marks_only(valve), str(_marks()))
	valve.hide()
	var next: Node3D = boss.works.nearest(_game.player.shown_position(), 2)
	_t.check("P6 and it moves on when that valve is spent", next != valve and next in boss.works.vents and _marks_only(next), str(_marks()))
	valve.show()
	boss.works.no_gain(boss.works.STUCK_S[boss.phase])
	boss.jump_to_phase(2)
	var anew: Works = boss.works
	var _anew := _t.eq("P5 each phase begins anew", anew.telling(2), "start")
	await _stuck_line(boss, "Roll over the valves")
	# The wait poured iron over the wheels, and none is marked under red (brindle_way_in_test). A fresh phase is dry.
	boss.jump_to_phase(2)
	valve = boss.works.nearest(_game.player.shown_position(), 2)
	boss._posture.staggered = true
	_t.eq("P5 a stagger in phase two keeps the row and its glyph", [boss.staggered(), _plate_row()], [true, _row("slam_caps", "Roll over the valves")])
	_t.check("P6 and the marker stays on the valve", _marks_only(valve), str(_marks()))
	boss._posture.staggered = false
	plate.advance(0.016)
	_t.eq("P4 jump_to_phase(2) turns the parts", plate.phase_pips(), ["spent", "live", "ahead"])
	_t.check("P4 and cracks the spent one", plate.turn_age() >= 0.0)
	for size in SIZES:
		hud.layout(size)
		var tag := "%dx%d" % [int(size.x), int(size.y)]
		var rect := Rect2(plate.position, plate.size)
		var objective: Rect2 = hud.piece_rects()["top"][0]
		_t.check("P4 %s plate top-centre, inside the screen" % tag, absf(rect.get_center().x - size.x * 0.5) < 2.0 and rect.position.y >= 0.0 and rect.end.y < size.y * 0.5, str(rect))
		_t.check("P4 %s plate clear of the objective plate" % tag, not rect.intersects(objective), "plate %s objective %s" % [rect, objective])
	hud.layout(hud._screen_size())
	# The valves stand still. A load swings.
	var named: Array = boss.plate_targets()
	if _t.check("P6 (premise) phase two names a valve to hit", named.size() == 1, str(named)):
		_marker_checks(named[0]["at"])
		await _sight_checks(named[0]["at"])


# The row the plate holds, what is written of it now, its glyph, and the line it would write.
func _plate_row() -> Array:
	var reading: Dictionary = _game.hud.objective_reading()
	var id: String = reading["id"]
	if T.plant_active("--plant-wrong-line") and id == "slam_caps":
		id = "shoot_magnets"
	return [id, reading["words"], reading["icon"], Objectives.words(id)]


static func _row(id: String, line: String) -> Array:
	return [id, "", Objectives.glyph(id), line]


# Whether the row's markers are one, and it stands on this thing.
func _marks_only(thing: Node3D) -> bool:
	var at: Array = _marks()[0]
	if T.plant_active("--plant-cockpit-mark") and thing == _game.boss.works.loads[0]:
		at = [_game.boss.ship.cockpit_point()]
	return at.size() == 1 and at[0].distance_to(thing.global_position) < 0.5


# The line is written as the phase begins, and not again while the player gets on. One who has gained nothing for
# STUCK_S reads it once more, only while no red mark is on the ground.
func _stuck_line(boss, line: String) -> void:
	var said := {}
	var over := 0
	var hidden := 0
	var last := -1
	var gap := INF
	var ticks := 0
	var early := 0
	if T.plant_active("--plant-no-start"):
		var works: Works = boss.works
		works.enter(2 if boss.phase == 2 else 1)
		works.wait_anew()
	for i in 12 * Engine.physics_ticks_per_second:
		_game.run.heal(1000.0)
		await physics_frame
		if _game.hud.objective_reading()["words"] != "":
			early += 1
		elif early > 0:
			break
	var _start := _t.check("P5 the round begins with its line, once", early >= Objectives.StuckLine.READ_SECONDS * Engine.physics_ticks_per_second
		and early <= Objectives.StuckLine.SECONDS * 1.5 * Engine.physics_ticks_per_second, "%d ticks" % early)
	var wait: float = boss.works.STUCK_S[boss.phase]
	var turns := 0
	boss.works.score(boss.phase, boss.works.mouth())
	for i in boss.works.QUOTAS[boss.phase] - 2:
		boss.works.no_gain(wait * (1.2 if T.plant_active("--plant-hasty-line") else 0.9))
		for k in 8:
			_game.run.heal(1000.0)
			await physics_frame
			turns += 1 if boss.works.stuck() or _game.hud.objective_reading()["words"] != "" else 0
		boss.works.score(boss.phase, boss.works.mouth())
	_t.eq("P5 one who keeps hitting never reads one", turns, 0)
	boss.works.enter(boss.phase)
	boss.works.no_gain(boss.works.STUCK_S[boss.phase])
	_t.check("P5 (premise) nothing gained for long is being stuck", boss.works.stuck() and boss.plate_reading()["stuck"])
	for i in 25 * Engine.physics_ticks_per_second:
		_game.run.heal(1000.0)
		await physics_frame
		var words: String = _game.hud.objective_reading()["words"]
		if words != "":
			said[words] = true
			ticks += 1
			over += 1 if Threat.warning_up(self) else 0
			hidden += 1 if _covers_the_way() else 0
			if last >= 0 and i > last + 1:
				gap = minf(gap, float(i - last) / Engine.physics_ticks_per_second)
			last = i
	_t.eq("P5 a stuck player reads this phase's line", said.keys(), [line])
	_t.eq("P5 and it covers neither the ball nor the way ahead of it", hidden, 0)
	_t.check("P5 once gone it stays away for a while", gap >= Objectives.StuckLine.AWAY_SECONDS - 0.05, "%.2f s" % gap)
	_t.check("P5 once, for a few seconds, and never while a mark warns", over == 0 and ticks >= Objectives.StuckLine.READ_SECONDS * Engine.physics_ticks_per_second
		and ticks <= Objectives.StuckLine.SECONDS * 1.5 * Engine.physics_ticks_per_second, "%d ticks, %d over a mark" % [ticks, over])
	boss.works.score(boss.phase, boss.works.mouth())
	_t.check("P5 and a gain ends it", not boss.works.stuck() and not boss.plate_reading()["stuck"])


# Whether the written line lies over the ball or over the ground it rolls onto next, straight on or in a turn.
func _covers_the_way() -> bool:
	var cam: Camera3D = _game.camera.cam
	var ball: Vector3 = _game.player.shown_position()
	var ahead: Vector3 = -cam.global_basis.z.slide(Vector3.UP).normalized()
	var line: Rect2 = _game.hud.objective_rect()
	if T.plant_active("--plant-line-in-the-way"):
		line.position = cam.unproject_position(ball)
	for metres in [0.0, 5.0, 10.0, 20.0, 40.0]:
		for turn in [-25.0, 0.0, 25.0]:
			var at: Vector3 = ball + ahead.rotated(Vector3.UP, deg_to_rad(turn)) * metres
			if line.intersects(_round(cam, at)):
				return true
	return false


# The ball's own size on the screen at this spot.
func _round(cam: Camera3D, at: Vector3) -> Rect2:
	var middle := cam.unproject_position(at)
	var half := middle.distance_to(cam.unproject_position(at + cam.global_basis.x))
	return Rect2(middle - Vector2(half, half), Vector2(half, half) * 2.0)


# What the markers point at for the row the plate shows now: the places, the tag they wear and the
# glyph they carry to the view's edge ("" when there is none or they differ). The HUD hands the
# markers the row and its glyph each frame; here they are handed over.
func _marks() -> Array:
	var markers = _game.hud.edge_markers
	var row := _plate_row()
	markers.objective_id = row[0]
	markers.objective_icon = row[2]
	var targets: Array = markers.targets()
	var same := targets.all(func(t): return t["kind"] == "boss_arena_entered" and t["mark"] and t["icon"] == targets[0]["icon"] and t["tag"] == targets[0]["tag"])
	return [targets.map(func(t): return t["at"]), targets[0]["tag"] if same and not targets.is_empty() else "", targets[0]["icon"] if same and not targets.is_empty() else ""]


# One target looked at from 20 m wears the one disc, big enough to see and without a word, inside the
# play view; with the camera turned away only his own head stands at the edge.
func _marker_checks(at: Vector3) -> void:
	var markers = _game.hud.edge_markers
	var cam: Camera3D = _game.camera.cam
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var was := cam.global_transform
	var view: Rect2 = EdgeMarkers.view_rect(size)
	_marks()
	cam.look_at_from_position(at + Vector3(0.0, 0.0, 20.0), at)
	var want: Vector2 = cam.unproject_position(at)
	var marks: Array = markers.markers(size).filter(func(m): return m.has("box"))
	var on: Array = marks.filter(func(m): return m["box"].has_point(want))
	_t.check("P6 the target in view wears the one mark", on.size() == 1, "markers %s, wanted one round %s" % [markers.markers(size), want])
	if on.size() == 1:
		var box: Rect2 = on[0]["box"]
		_t.check("P6 it is the ring that says hit this, big enough to see", on[0]["here"] and box.size.x >= BossSpot.RADIUS.x * 2.0, str(on[0]))
		_t.eq("P6 and it says so without a word", on[0]["tag"], "")
		_t.check("P6 it sits between the top and bottom bands", EdgeMarkers.view_rect(size).encloses(EdgeMarkers.mark_rect(box, "")),
			"mark %s room %s" % [EdgeMarkers.mark_rect(box, ""), EdgeMarkers.view_rect(size)])
	_t.eq("P6 a second thing to hit waits its turn", marks.size(), 1)
	markers._process(0.0)
	var shown: Array = markers._shown
	_t.check("P6 the marks on the screen are the marks asked for", not shown.is_empty())
	_t.eq("P6 a mark without a tag adds no word", Array(markers.drawn_words()), [])
	shown.append({"tag": "HIT"})
	_t.eq("P6 a tag is counted as a word on the screen", Array(markers.drawn_words()), ["HIT"])
	shown.pop_back()
	var crowd: Array[Rect2] = [Rect2(100, 100, 80, 40)]
	_t.eq("P6 a tag has no room over another mark", [EdgeMarkers._free(Rect2(150, 120, 40, 20), Rect2(0, 0, 400, 400), crowd), EdgeMarkers._free(Rect2(200, 200, 40, 20), Rect2(0, 0, 400, 400), crowd),
		EdgeMarkers._free(Rect2(380, 200, 40, 20), Rect2(0, 0, 400, 400), crowd)], [false, true, false])
	# Two targets close together on the screen share one pair of brackets.
	var boxes: Array[Dictionary] = []
	for box in [Rect2(100, 100, 60, 60), Rect2(150, 110, 60, 60), Rect2(400, 100, 60, 60)]:
		EdgeMarkers._group(boxes, {"box": box, "color": Color.WHITE, "tag": "VALVE", "targets": [box]})
	_t.eq("P6 boxes that touch share one pair of brackets", boxes.map(func(g): return [g["box"], g["targets"].size()]),
		[[Rect2(100, 100, 110, 70), 2], [Rect2(400, 100, 60, 60), 1]])
	# A box that bridges two groups takes both, and then a third that only the grown box touches.
	var chain: Array[Dictionary] = []
	for box in [Rect2(0, 0, 40, 40), Rect2(100, 0, 40, 40), Rect2(60, 60, 30, 30), Rect2(35, 30, 70, 35)]:
		EdgeMarkers._group(chain, {"box": box, "color": Color.WHITE, "tag": "VALVE", "targets": [box]})
	_t.eq("P6 a box that joins groups takes every group the joined box touches", chain.map(func(g): return [g["box"], g["targets"].size()]), [[Rect2(0, 0, 140, 90), 4]])
	# A thing at the room's rim keeps its brackets: they move the least it takes to stand in the
	# room while its middle stays inside them, and the tag goes under when there is no room over.
	var room: Rect2 = EdgeMarkers.view_rect(size)
	var rim := Rect2(room.get_center().x - 30.0, room.position.y - 10.0, 60.0, 60.0)
	var slid: Rect2 = EdgeMarkers._slid(rim, room)
	_t.check("P6 brackets at the room's rim slide into it, round the thing still", room.encloses(EdgeMarkers.mark_rect(slid, "")) and slid.has_point(rim.get_center())
			and slid.position.x == rim.position.x, "%s to %s in %s" % [rim, slid, room])
	_t.check("P6 with no room over them the tag fits under", not room.encloses(EdgeMarkers.mark_rect(slid, "SCOOTER")) and room.encloses(EdgeMarkers.mark_rect(slid, "SCOOTER", true))
			and EdgeMarkers.tag_rect(slid, "SCOOTER", true).position.y > slid.end.y)
	var out_of_room := Rect2(room.get_center().x - 30.0, room.position.y - 45.0, 60.0, 60.0)
	_t.eq("P6 brackets whose thing is out of the room are left where they are", EdgeMarkers._slid(out_of_room, room), out_of_room)
	# Under the top band a mark would cover the plate: the target goes to the edge instead.
	var high := Vector2.ZERO
	for drop in 80:
		cam.look_at_from_position(at + Vector3(0.0, 0.0, 20.0), at + Vector3.DOWN * (4.0 + drop * 0.5))
		high = cam.unproject_position(at)
		if high.y < room.position.y - 2.0:
			break
	if _t.check("P6 (premise) the target projects on screen under the top band", Rect2(Vector2.ZERO, size).has_point(high) and high.y < room.position.y, "at %s, room %s" % [high, room]):
		_t.check("P6 a target under the top band goes to the edge, with no brackets", markers.markers(size).all(func(m): return not m.has("box") or not m["box"].has_point(high)),
			"markers %s" % [markers.markers(size)])
	# Away from the cap and from Brindle, who stands on the cap's other side.
	var eye := at + Vector3(0.0, 0.0, 20.0)
	var hull: Vector3 = _game.boss.ship.hull.global_position
	var aside := -(eye.direction_to(at) + eye.direction_to(Vector3(hull.x, eye.y, hull.z)))
	cam.look_at_from_position(eye, eye + aside)
	var away: Array = markers.markers(size)
	_t.check("P6 out of view, the sign of a valve alone stands at the edge of the play view", away.size() == 1
			and away[0].get("head", "") == "cog" and _on_rim(view, away[0]["at"]), "markers %s" % [away])
	cam.global_transform = was


# A mark is only as true as the picture under it (PC film of PR 729): a wall between the camera and
# the thing leaves faint brackets and no tag, and a comic panel over the thing takes no mark.
func _sight_checks(at: Vector3) -> void:
	var markers = _game.hud.edge_markers
	var cam: Camera3D = _game.camera.cam
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var was := cam.global_transform
	var cam_processing: bool = _game.camera.is_processing()
	_game.camera.set_process(false)
	_marks()
	# From inside the bowl: behind a valve there is only the bank.
	var inward: Vector3 = (_game.boss.arena.global_position - at).slide(Vector3.UP).normalized()
	cam.look_at_from_position(at + inward * 20.0, at)
	var want: Vector2 = cam.unproject_position(at)
	_t.check("P7 (premise) nothing stands between the camera and the cap", markers.in_sight(cam, at))
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.0, 12.0, 0.5)
	shape.shape = box
	wall.add_child(shape)
	_game.add_child(wall)
	wall.look_at_from_position(at + inward * 10.0, at)
	await _frames(2)
	# A post in passing does not count, so the wall has to stand a while.
	var stood := 0.0
	while stood < EdgeMarkers.DIM_AFTER_S + 0.1:
		cam.look_at_from_position(at + inward * 20.0, at)
		await process_frame
		stood += root.get_process_delta_time()
	cam.look_at_from_position(at + inward * 20.0, at)
	_t.check("P7 a wall between the camera and the thing hides it", not markers.in_sight(cam, at))
	var on: Array = markers.markers(size).filter(func(m): return m.has("box") and m["box"].has_point(want))
	_t.check("P7 behind a wall the mark is faint", on.size() == 1 and on[0]["tag"] == "" and on[0]["color"].a < 0.5,
		"marks %s" % [on])
	wall.free()
	await _frames(2)
	cam.look_at_from_position(at + inward * 20.0, at)
	var edges: int = markers.markers(size).filter(func(m): return m.has("dir")).size()
	var panel := Control.new()
	panel.add_to_group(FlourishPlayer.AVOID_GROUP)
	_game.hud.add_child(panel)
	panel.position = want - Vector2(150.0, 150.0)
	panel.size = Vector2(300.0, 300.0)
	var panel_rect := Rect2(panel.position, panel.size)
	var shown: Array = markers.markers(size)
	_t.check("P7 a comic panel over the thing takes no mark, at the edge or round it",
		shown.all(func(m): return not m.has("box") or not m["box"].intersects(panel_rect)) and shown.filter(func(m): return m.has("dir")).size() == edges,
		"marks %s" % [shown])
	panel.free()
	cam.global_transform = was
	_game.camera.set_process(cam_processing)


static func _on_rim(view: Rect2, at: Vector2) -> bool:
	var on_side := absf(at.x - view.position.x) < 1.0 or absf(at.x - view.end.x) < 1.0
	var on_end := absf(at.y - view.position.y) < 1.0 or absf(at.y - view.end.y) < 1.0
	return view.grow(1.0).has_point(at) and (on_side or on_end)


# Last, since the stun and the eject leave the fight where no other check wants it.
func _late_phase_rows() -> void:
	var boss = _game.boss
	if not _t.check("P5 the fight is still live", boss.active(), "state %s" % boss.state):
		return
	boss.jump_to_phase(3)
	var lure := _row("bait_charge", "Lure him into the wall")
	_t.eq("P5 phase three: lure him into the wall", _plate_row(), lure)
	_t.eq("P6 the wall has no one place, so nothing is marked", _marks(), [[], "", ""])
	boss._posture.staggered = true
	_t.eq("P5 a stagger between charges keeps the row and its glyph", [boss.charge_coming(), _plate_row()], [false, lure])
	_t.eq("P6 and marks nothing", _marks(), [[], "", ""])
	# A stagger does not hold a charge back. From the commit (the lane's tell) to the end of the run the row stays.
	boss._commit_charge()
	_t.eq("P5 a charge committed through the stagger keeps the row", [boss.staggered(), boss.charge_coming(), _plate_row()], [true, true, lure])
	_t.eq("P6 and marks nothing", _marks(), [[], "", ""])
	boss._charge["state"] = boss.CHARGE_RUN
	_t.eq("P5 and through the run", [boss.charging(), _plate_row()], [true, lure])
	boss._posture.staggered = false
	boss._stun(2.0)
	_t.eq("P5 a stun keeps the row and its glyph", [boss.charge_coming(), _plate_row()], [false, lure])
	var open: Vector3 = boss.ship.hull.global_position
	_t.check("P6 while he is open the one marker is on him and says to ram him", _marks()[0].size() == 1 and _marks()[1] == "RAM"
		and Vector2(_marks()[0][0].x - open.x, _marks()[0][0].z - open.z).length() < 3.0 and not T.plant_active("--plant-lure-only"), str(_marks()))
	boss.on_struck(boss.ship.hull, "ram", "", {"punch": 400.0})
	_t.eq("P6 and the ram that counts takes it away", _marks(), [[], "", ""])
	_t.eq("P5 with no second step", _game.hud.objective_reading()["step"], 0)
	boss._begin_eject()
	_t.eq("P5 the eject: the scooter", _plate_row(), _row("ram_scooter", "Ram the Admiral's scooter"))
	_t.check("P6 and the marker follows the scooter", _marks_only(boss.scooter), str(_marks()))
	# The scooter lands across the arena from the ball, often with the wreck between: the wreck is
	# world from the eject on and hides what is behind it like any wall.
	await _frames(2)
	var cam: Camera3D = _game.camera.cam
	var was := cam.global_transform
	var hull: Vector3 = boss.ship.hull.global_position
	cam.look_at_from_position(hull + Vector3(0.0, 0.0, 20.0), hull)
	_t.check("P7 the wreck hides a thing behind it", not _game.hud.edge_markers.in_sight(cam, hull + Vector3(0.0, 0.0, -20.0)))
	cam.global_transform = was


func _pause_checks() -> void:
	var menu = _game.get_node("PauseMenu")
	var read = menu.build_read
	# Stop the preview's turn first, so the facing check reads the opening pose however slow the run.
	read.set_process(false)
	for held in [[], Panels.ROWS.keys()]:
		_game.run.panels.clear()
		for id in held:
			for n in 3:
				_game.run.panels.append(String(id))
		menu._show_build()
		var label := "all twelve panels" if held.size() > 0 else "no panels"
		# W1-46: the pilot's own shell turns in the view, never the grey stand-in sphere.
		_t.check("R2 %s: the view wears the pilot's shell" % label, not read._worn.is_empty() and read._worn.core.is_inside_tree() and read._ball == null, str(read._worn.keys()))
		var pilot: Node3D = read._worn.pod.get_node_or_null("AnimatedPilot")
		_t.check("R2 %s: the pilot's model is in the shell" % label, pilot != null and pilot.scene_file_path.contains("pilot_"))
		_t.check("R2 %s: the preview opens with the pilot facing the eye" % label, (-read._worn.pod.global_basis.z).dot(Vector3.BACK) > 0.9)
		var cores: Array = read._pivot.get_children().filter(func(n): return n.name == "HeroCore" and not n.is_queued_for_deletion())
		_t.eq("R2 %s: one shell, never a pile of them" % label, cores.size(), 1)
		_t.eq("R1 %s: one stat line each" % label, read.lines.size(), maxi(1, held.size()))
		if held.size() > 0 and BallLooks.PLATED.has(_game.presentation.hero_assets.ball_look()):
			var parts: Array = read.shell.find_children("*", "MultiMeshInstance3D", false, false)
			_t.eq("R2 the grown preview wears the held panels", read.shell.shown_count(), _game.run.panels.size())
			_t.check("R2 every panel leaves the same window as the shell", not parts.is_empty() and parts.all(func(part):
				var material = part.multimesh.mesh.surface_get_material(0)
				return material is ShaderMaterial and material.get_shader_parameter("held") == true))
		for size in SIZES:
			menu.lay_build(size)
			var tag := "%dx%d %s" % [int(size.x), int(size.y), label]
			var rect := Rect2(read.position, read.size)
			var column_left: float = (size.x - menu.column_width()) * 0.5
			_t.check("R1 %s inside the screen" % tag, Rect2(Vector2.ZERO, size).encloses(rect), str(rect))
			_t.check("R1 %s left of the pause column, clear of it" % tag, rect.end.x <= column_left - 8.0, "read %s column from x %s" % [rect, column_left])
			_t.check("R1 %s ball view at least VIEW_MIN tall" % tag, read._frame.custom_minimum_size.y >= BuildRead.VIEW.y * BuildRead.VIEW_MIN - 0.5, str(read._frame.custom_minimum_size))
		if held.size() > 0:
			menu.lay_build(SHORT)
			var rect := Rect2(read.position, read.size)
			var view_y: float = read._frame.custom_minimum_size.y
			_t.check("R1 short screen: the view shrinks, not below VIEW_MIN", view_y < BuildRead.VIEW.y and view_y >= BuildRead.VIEW.y * BuildRead.VIEW_MIN - 0.5, str(view_y))
			_t.check("R1 short screen: the read stays on screen", Rect2(Vector2.ZERO, SHORT).encloses(rect), str(rect))
	await _opening_tags(menu)


func _opening_tags(menu: Node) -> void:
	var prior_seed: int = _game.run.run_seed
	var prior_panels := Array(_game.run.panels).duplicate()
	var read = menu.build_read
	var eight := ["punch_rivet", "fin_plate", "splash_skirt", "ram_bumper",
		"vent_louvre", "winch_drum", "hull_tile", "rope_spool"]
	# Count every fitted kind, even the ones on the back of the turning shell.
	for seed_value in TAG_SEEDS:
		for stack in [eight, Panels.ROWS.keys()]:
			_game.run.run_seed = seed_value
			_game.run.panels.assign(stack + stack + stack.slice(0, 4))
			read.refresh(_game.run)
			for screen in [SIZES[0], SHORT]:
				menu.lay_build(screen)
				for tick in 4:
					await process_frame
				_check_pins(read, Panels.counts(_game.run.panels), screen, seed_value)
	_game.run.run_seed = prior_seed
	_game.run.panels.assign(prior_panels)
	read.set_process(true)


func _check_pins(read: Control, counts: Dictionary, screen: Vector2, seed_value: int) -> void:
	var pins: Control = read.find_child("FittedPanels", true, false)
	var tag := "R2 %d panels, seed %d at %dp" % [counts.size(), seed_value, int(screen.y)]
	if not _t.check(tag + " each fitted kind has a pin", pins != null and pins.get_child_count() == counts.size()):
		return
	var frame := pins.get_global_rect()
	var pilot := frame.grow_individual(-0.24 * frame.size.x, 0.0, -0.24 * frame.size.x, 0.0)
	var occupied := [pilot]
	var missing := counts.duplicate()
	var collisions := []
	for pin in pins.get_children():
		var box: Rect2 = pin.get_global_rect()
		if not frame.encloses(box) or not box.has_area() or occupied.any(func(other): return other.intersects(box)):
			collisions.append(box)
		occupied.append(box)
		var mark: TextureRect = pin.get_child(0)
		var count: Label = pin.get_child(1)
		if count.get_theme_font_size("font_size") < UiTokens.CAPTION or not mark.texture is AtlasTexture:
			continue
		for id in missing.keys():
			var fitted := EquipmentMarks.for_id(id) as AtlasTexture
			if fitted != null and mark.texture.atlas == fitted.atlas and mark.texture.region == fitted.region and count.text == "×%d" % counts[id]:
				missing.erase(id)
				break
	_t.check(tag + " all pictures match their fitted counts", missing.is_empty(), str(missing))
	_t.check(tag + " every pin fits without covering a neighbour or the pilot", collisions.is_empty(), str(collisions))
