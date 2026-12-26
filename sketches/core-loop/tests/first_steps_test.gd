extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PartCard := preload("res://src/ui/part_card.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# The FIRST-TIMER lessons (ui/first_steps.gd) on a fresh profile:
#   - nothing shows on the drop. The drive keys come to a ball that has lain still for DRIVE_WAIT, as keys and no word,
#     and say so on the bus; a ball that rolls starts the wait over, and somebody who speaks then keeps the card;
#   - a chosen part waits for Drive and the crew. A field pickup rides above the ball's top edge, clear
#     of the drive row, of the ball verbs' row at the same height and of the aim reticle;
#   - DRIVE_LEARNED seconds of steering takes them down and counts one use; three uses retire them;
#   - a staggered Warden shows no key on the ground or beside it, and Ctrl alone in the air above it;
#   - a skip that is the job is asked for the same way, at the skip;
#   - a slam at the open core counts, one far from it does not, three retire the lesson, and the
#     count persists.

# The clear pixels a part's name keeps over the prompt rows beside the ball.
const NAME_CLEAR := 16.0
const STEP_RATES := [60, 90, 120]
const WAIT_S := 4.0

# A Warden stand-in: the lesson reads only staggered() and where it stands.
class OpenCore:
	extends Node3D

	var mount_driver = null

	func staggered() -> bool:
		return true


class PlateStub:
	extends Node

	var at := Vector3.ZERO
	var state := "intact"

	func ids() -> Array[String]:
		return ["crate", "plate"]

	func break_by_of(id: String) -> String:
		return "slam" if id == "plate" else "any"

	func state_of(_id: String) -> String:
		return state

	func bounds_of(_id: String) -> AABB:
		return AABB(at - Vector3(2.5, 0.12, 2.5), Vector3(5.0, 0.24, 5.0))


class PlateRow:
	extends Node

	var pieces: Array[AABB] = []

	func ids() -> Array:
		return range(pieces.size()).map(func(i): return str(i))

	func break_by_of(_id: String) -> String:
		return "slam"

	func state_of(_id: String) -> String:
		return "intact"

	func bounds_of(id: String) -> AABB:
		return pieces[int(id)]


class HoistStub:
	extends RefCounted

	var what := "skip"
	var at := Vector3.ZERO

	func machine_runs() -> bool:
		return true

	var pit := self
	var slams := -1

	func plate_targets(_warden) -> Array:
		return [{"what": what, "at": at}]

	func takes_slam(landing: Vector3, _from_above := false) -> bool:
		return Vector2(landing.x - at.x, landing.z - at.z).length() <= 4.0


var _game
var _failures := 0
var _wait := 0
var _started := false
var _prompts: Array[String] = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


# Long enough for a key that waits for its moment to come.
func _ask(lessons) -> void:
	lessons.step(lessons.SLAM_SETTLE + 0.05)


func _words(lessons) -> Array:
	return Array(lessons.drawn_words())


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	if not _started:
		_started = true
		_game.ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		_game.events.prompt_shown.connect(func(verb: String): _prompts.append(verb))
		_game.flow.press_start()
		_game.flow.choose_class(0)
		return false
	_wait += 1
	if _wait < 3:
		return false
	var lessons = _game.hud.first_steps
	var profile = _game.hud.profile
	_lie_still(lessons)
	lessons.step(0.016)
	_report("no driving lesson on the drop", not "roll" in lessons.shown_ids() and not lessons.drive_leads(), str(lessons.shown_ids()))
	lessons.step(lessons.DRIVE_WAIT)
	_report("drive shows once the ball has lain still", "roll" in lessons.shown_ids() and _words(lessons).size() == 4 and "roll" in _prompts,
		"shown %s, words %s, prompts %s" % [lessons.shown_ids(), _words(lessons), _prompts])
	var ball_x: float = _game.camera.cam.unproject_position(_game.player.shown_position()).x
	var placed: Array = lessons._placements()
	var row_end: float = placed[0]["at"].x + lessons.row_width(placed[0]["parts"]) if not placed.is_empty() else INF
	_report("the drive row ends left of the ball", row_end < ball_x,
		"row ends at x %.0f, ball at x %.0f (the ball verbs' prompts sit to its right)" % [row_end, ball_x])
	var cam_now: Camera3D = _game.camera.cam
	var rim: float = cam_now.unproject_position(_game.player.shown_position() - cam_now.global_basis.x * Tuning.RADIUS).x
	_report("drive leaves the shell visible at the drop", row_end <= rim - lessons.GAP,
		"drive ends %.0f, shell starts %.0f" % [row_end, rim])
	var ball_top: float = cam_now.unproject_position(_game.player.shown_position() + cam_now.global_basis.y * Tuning.RADIUS).y
	var row_top: float = placed[0]["at"].y - lessons.KEY_H * 0.5 if not placed.is_empty() else -INF
	var effects: Dictionary = _game.presentation.vfx.spawned
	var before := int(effects.get("part_gained", 0))
	_starting_part(lessons)
	var fitted := int(effects.get("part_gained", 0))
	_report("the starter badge keeps the pickup flare off the reticle", fitted == before, str(effects))
	_game.run.add_part("rivet_plating", "pickup")
	_report("a field pickup still fires its flare", int(effects.get("part_gained", 0)) == fitted + 1, str(effects))
	_game.hud._process(0.0)
	_report("a pickup during the driving lesson puts no name card over it", not _game.hud.part_name.visible,
		"showing %s" % _game.ctx.screen_busy.showing())
	# Where the name sits when it is up, against the lesson's rows as they stood.
	_game.ctx.screen_busy.drop_all()
	_game.ctx.screen_busy.claim("hud:part", ScreenBusy.Rank.VICTORY)
	_game.hud.part_name.show_part("rivet_plating")
	_game.hud._process(0.0)
	var name_rect: Rect2 = _game.hud.part_name.rect()
	_report("a part's name rides above the ball, clear of the prompts beside it",
		name_rect.size.x > 0.0 and name_rect.end.y <= ball_top and name_rect.end.y <= row_top - NAME_CLEAR,
		"name %s, ball top y %.0f, prompt rows' top y %.0f (wants %.0f px clear)" % [name_rect, ball_top, row_top, NAME_CLEAR])
	var ring: Rect2 = _game.hud.part_name.avoid
	_report("and steps over the aim reticle", ring.size.x > 0.0 and ring.has_point(root.get_visible_rect().size * 0.5) and not name_rect.intersects(ring),
		"name %s, reticle box %s" % [name_rect, ring])

	_game.player.intent.move = Vector2.ZERO
	var stage: int = _game.flow.state
	_game.flow.state = _game.flow.BOSS
	_lie_still(lessons)
	lessons.step(lessons.DRIVE_WAIT)
	_report("an unlearned Drive never covers the boss targets", not lessons.drive_leads() and not "roll" in lessons.shown_ids(),
		str(lessons.shown_ids()))
	_game.flow.state = stage
	for hz in [60, 90, 120]:
		var wrong := _wait_faults(lessons, hz)
		_report("the lesson waits for a ball at rest at %d Hz" % hz, wrong.is_empty(), str(wrong))
		_lie_still(lessons)
		lessons.step(lessons.DRIVE_WAIT)
		lessons.visible = false
		lessons.step(lessons.DRIVE_LEAD + 0.1)
		var held: bool = lessons.drive_leads() and lessons.shown_ids().is_empty()
		lessons.visible = true
		lessons.step(lessons.DRIVE_LEAD + 0.1, true)
		held = held and lessons.drive_leads()
		var ticks := 0
		while lessons.drive_leads() and ticks < hz * 4:
			lessons.step(1.0 / hz)
			ticks += 1
		_report("drive gets its own turn at %d Hz, then the crew can speak even at rest" % hz,
			held and absf(float(ticks) / hz - lessons.DRIVE_LEAD) <= 1.01 / hz and "roll" in lessons.shown_ids(),
			"held %s, ticks %s, shown %s" % [held, ticks, lessons.shown_ids()])
	_planted_wait(lessons)
	_lie_still(lessons)
	_game.player.intent.move = Vector2(0.0, 1.0)
	for i in int(ceil(lessons.DRIVE_LEARNED / 0.1)) + 1:
		lessons.step(0.1)
	_report("steering takes it down", not lessons.drive_leads() and not "roll" in lessons.shown_ids() and profile.uses("roll") == 1,
		"shown %s, roll uses %d" % [lessons.shown_ids(), profile.uses("roll")])
	for i in 2:
		lessons.new_run()
		for j in int(ceil(lessons.DRIVE_LEARNED / 0.1)) + 1:
			lessons.step(0.1)
	lessons.new_run()
	lessons.step(0.016)
	_report("three runs retire it", lessons.retired("roll") and not lessons.drive_leads() and not "roll" in lessons.shown_ids(),
		"roll uses %d, shown %s" % [profile.uses("roll"), lessons.shown_ids()])

	var real_warden = _game.flow.warden
	var core := OpenCore.new()
	_game.add_child(core)
	var cam: Camera3D = _game.camera.cam
	_game.player.reset_to(_game.player.shown_position() + Vector3.UP * 6.0, Vector3.ZERO)
	# No physics runs between here and the asking, so the fresh ball's brake is let go by hand.
	_game.player.kit.brake_from_ground = false
	_game.player.body().gravity_scale = 0.0
	var below: Vector3 = _game.player.shown_position() + Vector3.DOWN * 5.0
	core.global_position = below
	_game.flow.warden = core
	_game.player.state.grounded = true
	_ask(lessons)
	var grounded := _words(lessons)
	_game.player.state.grounded = false
	_ask(lessons)
	var airborne := _words(lessons)
	core.global_position = below + Vector3(lessons.SLAM_REACH + 3.0, 0.0, 0.0)
	_ask(lessons)
	_ask(lessons)
	var beside := _words(lessons)
	core.global_position = below
	_report("the open core teaches the slam", grounded.is_empty() and airborne == ["Ctrl"] and beside.is_empty() and "slam" in _prompts,
		"ground %s, air %s, beside %s, prompts %s" % [grounded, airborne, beside, _prompts])
	var hoist := HoistStub.new()
	var ball: Vector3 = _game.player.shown_position()
	core.mount_driver = hoist
	core.global_position = ball + Vector3(90.0, 0.0, 0.0)
	var shown_by_skip := []
	for off: float in [60.0, 25.0, 0.0]:
		hoist.at = ball + Vector3(off, -5.0, 0.0)
		_ask(lessons)
		shown_by_skip.append(_words(lessons))
	_report("a skip that is the job asks for the slam only from above it", shown_by_skip == [[], [], ["Ctrl"]] and not lessons.core_open(),
		"60, 25 and 0 m off: %s, core open %s" % [shown_by_skip, lessons.core_open()])
	# Before the first slam of a fight the skip shows both keys to a ball on the ground, also to a player who has done it.
	var learned: int = profile.uses("slam")
	profile.glyph_uses["slam"] = 5
	hoist.at = ball - cam.global_basis.z * 20.0
	_game.player.state.grounded = true
	var on_ground := []
	for slams: int in [0, 1]:
		hoist.slams = slams
		_ask(lessons)
		on_ground.append(_words(lessons))
	hoist.slams = 0
	_game.player.kit.hooked = true
	_ask(lessons)
	var on_hook := _words(lessons)
	_game.player.kit.hooked = false
	_game.player.state.grounded = false
	hoist.at = ball + Vector3.DOWN * 5.0
	hoist.slams = 0
	_ask(lessons)
	var over := _words(lessons)
	profile.glyph_uses["slam"] = learned
	hoist.slams = -1
	_report("before the first slam of the fight a skip shows the jump and the slam", on_ground == [["Space", "Ctrl"], []] and over == ["Ctrl"],
		"on the ground before and after it %s, over the skip %s" % [on_ground, over])
	_report("while the hook has that key the skip shows neither", on_hook.is_empty(), str(on_hook))
	hoist.what = "ram"
	_ask(lessons)
	_report("a machine that asks for a ram shows no slam keys", not "slam" in lessons.shown_ids(), "shown %s" % [lessons.shown_ids()])
	core.mount_driver = null
	_game.events.slammed.emit(core.global_position + Vector3(lessons.SLAM_REACH + 1.0, 0.0, 0.0), 1.0, 1.0)
	var far_uses: int = profile.uses("slam")
	for i in 3:
		_game.events.slammed.emit(core.global_position, 1.0, 1.0)
	lessons.step(0.016)
	_report("three slams on the core retire it", far_uses == 0 and lessons.retired("slam") and not "slam" in lessons.shown_ids(),
		"a slam %.0f m off counted %d; slam uses %d, shown %s" % [lessons.SLAM_REACH + 1.0, far_uses, profile.uses("slam"), lessons.shown_ids()])
	_game.flow.warden = real_warden
	core.queue_free()
	_game.events.slammed.emit(Vector3.ZERO, 1.0, 1.0)

	var reread := UiProfile.new(_game.storage_dir)
	_report("persisted", reread.uses("roll") == 3 and reread.uses("slam") == 3,
		"a profile read back holds roll %d, slam %d (a slam with no open core adds none)" % [reread.uses("roll"), reread.uses("slam")])
	_plate_lesson(lessons)
	print("first_steps_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)
	return true


# A new run with an empty screen and a ball at rest that nobody steers.
func _lie_still(lessons) -> void:
	_game.player.set_velocity_now(Vector3.ZERO)
	_game.ctx.screen_busy.drop_all()
	lessons.new_run()


func _wait_faults(lessons, hz: int) -> Array[String]:
	var wrong: Array[String] = []
	_lie_still(lessons)
	var ticks := 0
	while not "roll" in lessons.shown_ids() and ticks < hz * 6:
		lessons.step(1.0 / hz)
		ticks += 1
	if absf(float(ticks) / hz - WAIT_S) > 1.01 / hz:
		wrong.append("came after %.2f s" % (float(ticks) / hz))
	if not lessons.drive_leads():
		wrong.append("did not take the free screen")
	_lie_still(lessons)
	for i in hz * 3:
		lessons.step(1.0 / hz)
	_game.player.set_velocity_now(Vector3(8.0, 0.0, 0.0))
	for i in hz * 6:
		lessons.step(1.0 / hz)
	_game.player.set_velocity_now(Vector3.ZERO)
	for i in hz * 3:
		lessons.step(1.0 / hz)
	if "roll" in lessons.shown_ids():
		wrong.append("a rolling ball did not start the wait over")
	_lie_still(lessons)
	_game.ctx.screen_busy.claim("moss", ScreenBusy.Rank.LINE)
	for i in hz * 5:
		lessons.step(1.0 / hz)
	if lessons.drive_leads() or not "roll" in lessons.shown_ids():
		wrong.append("a voice lost the card to it")
	_game.ctx.screen_busy.drop_all()
	return wrong


func _planted_wait(lessons) -> void:
	var source := FileAccess.get_file_as_string("res://src/ui/first_steps.gd")
	for fault in [["return _still_for >= DRIVE_WAIT", "return true"], ["_still_for = 0.0 if", "_still_for = _still_for if"], ['screen_busy.showing() != ""', "screen_busy == null"]]:
		var script := GDScript.new()
		script.source_code = source.replace(fault[0], fault[1])
		script.reload()
		var bent = script.new()
		bent.game = _game
		bent.profile = lessons.profile
		_report("planted, '%s' is found out" % fault[1], fault[0] in source and not _wait_faults(bent, 90).is_empty(), "")
		bent.free()


# A plate only a slam breaks: its key stands on it, where the ball would land, and only for a ball in the air above it.
func _plate_lesson(lessons) -> void:
	var kept: Dictionary = lessons.profile.glyph_uses.duplicate()
	var pieces = _game.ctx.destructibles
	lessons.profile.glyph_uses["slam"] = 0
	_game.flow.warden = null
	var stub := PlateStub.new()
	var ball: Vector3 = _game.player.shown_position()
	var ahead: Vector3 = (-_game.camera.cam.global_basis.z * Vector3(1.0, 0.0, 1.0)).normalized()
	stub.at = ball + ahead * 1.5 + Vector3.DOWN * 3.0
	_game.ctx.destructibles = stub
	_game.player.state.grounded = false
	lessons.new_run()
	_ask(lessons)
	var key: Vector3 = lessons.shown[0]["world"] if "slam" in lessons.shown_ids() else Vector3.INF
	_report("the slam key stands at the cracked plate, for a ball in the air above it", key.is_finite()
		and absf(key.x - stub.at.x) <= 2.5 and absf(key.z - stub.at.z) <= 2.5 and _words(lessons) == ["Ctrl"],
		"plate %s, key %s, words %s" % [stub.at, key, _words(lessons)])
	_game.player.state.grounded = true
	_ask(lessons)
	var rolling: bool = "slam" in lessons.shown_ids()
	_game.player.state.grounded = false
	stub.state = "shattered"
	_ask(lessons)
	_report("not on the ground, and not once the plate is broken", not rolling and not "slam" in lessons.shown_ids(), "rolling %s, broken %s" % [rolling, lessons.shown_ids()])
	# A saved count only rises, so count on from one above the file's.
	lessons.profile.glyph_uses["slam"] = 5
	stub.state = "intact"
	_ask(lessons)
	_game.events.slammed.emit(stub.at, 1.0, 1.0)
	_report("a slam on it counts", lessons.profile.uses("slam") == 6, "%d" % lessons.profile.uses("slam"))
	_plate_row(lessons, ahead)
	_game.ctx.destructibles = pieces
	stub.free()
	lessons.profile.glyph_uses.clear()
	lessons.profile.glyph_uses.merge(kept)


# After the first slam the key is on the ball. The ball asks for it for as long as the plate does, over its edge too.
func _plate_edge(lessons, row: PlateRow) -> void:
	lessons.profile.glyph_uses["slam"] = 1
	var player = _game.player
	var box: AABB = row.pieces[0]
	row.pieces = [box]
	var over := box.get_center() + Vector3.UP * 4.0
	var rim: float = box.size.x * 0.5 + lessons.PLATE_GROW
	var asked := []
	lessons.new_run()
	for off: float in [0.0, rim - 0.1, rim + 0.4, rim + lessons.KEPT_GROW + 0.5]:
		player.reset_to(over + Vector3.RIGHT * off, Vector3.ZERO)
		player.kit.brake_from_ground = false
		lessons.step(lessons.PLATE_HOLD + 0.05)
		asked.append([lessons.asking(), lessons.slam_asked(), lessons.key_at_thing(), _words(lessons).has("Ctrl")])
	_report("over the edge of a plate the ball asks for the slam as long as the plate does, and the plate shows no key",
		asked.slice(0, 3).all(func(row_of): return row_of == [true, true, false, false]) and not asked[3][1], str(asked))


# A row of plates has one key: at once off the lip, on the plate a slam from here would hit, and on to a later one
# no sooner than PLATE_HOLD, at every step rate. A fast ball passes a plate inside that hold, so the key may miss
# one out; it never goes back. Each plate is two pieces side by side.
func _plate_row(lessons, ahead: Vector3) -> void:
	lessons.profile.glyph_uses["slam"] = 0
	var player = _game.player
	var row := PlateRow.new()
	var from: Vector3 = player.shown_position() + Vector3.DOWN * 4.0
	for along in 4:
		for side in 2:
			row.pieces.append(AABB(from + ahead * (10.0 + along * 14.0) + ahead.cross(Vector3.UP) * (side * 5.0 - 2.5) - Vector3(2.5, 0.12, 2.5), Vector3(5.0, 0.24, 5.0)))
	_game.ctx.destructibles = row
	for hz: int in STEP_RATES:
		lessons.new_run()
		player.state.grounded = true
		lessons.step(1.0 / hz)
		var climbing: bool = "slam" in lessons.shown_ids()
		player.state.grounded = false
		var first := -1
		var keys := []
		var plates := []
		var changes := []
		for tick in hz:
			player.reset_to(from + ahead * (4.0 + 42.0 * tick / hz) + Vector3.UP * 6.0, ahead * 42.0)
			# No physics runs between here and the asking, so the fresh ball's brake is let go by hand.
			player.kit.brake_from_ground = false
			lessons.step(1.0 / hz)
			var asked: Array = lessons.shown.filter(func(lesson): return lesson["id"] == "slam")
			keys.append(asked.size())
			if asked.is_empty():
				continue
			if first < 0:
				first = tick
			var plate := int(((asked[0]["world"] - from).dot(ahead) - 6.0) / 14.0)
			if plates.is_empty() or plates.back() != plate:
				if not plates.is_empty():
					changes.append(tick)
				plates.append(plate)
		var gaps := range(1, changes.size()).map(func(i): return float(changes[i] - changes[i - 1]) / hz)
		_report("%d Hz: a row of plates has one key, at once off the lip, forward only, 0.4 s apart" % hz,
			not climbing and first == 0 and keys.max() == 1 and plates.size() >= 2
			and range(1, plates.size()).all(func(i): return plates[i] > plates[i - 1])
			and gaps.all(func(gap): return gap >= lessons.PLATE_HOLD - 1.0 / hz),
			"on the climb %s, first tick %d, plates %s, changes %s" % [climbing, first, plates, changes])
	_plate_edge(lessons, row)
	_game.ctx.destructibles = null
	row.free()


func _starting_part(lessons) -> void:
	var gate = _game.ctx.screen_busy
	var crew = _game.presentation.flourish
	var kit = _game.presentation.ceremony
	var key := "find:long_barrel"
	var banner = _game.hud.launch_card
	# A park writes its name only after the first smash. The badge belongs to that name, so the name is up here.
	if not banner.showing():
		banner.show_stage(_game.ctx.stages, _game.run.stage, Color.WHITE, "")
	var old_size: Vector2 = banner.extent()
	var heading: PackedStringArray = banner.drawn_words()
	StartPicks.apply(_game.run, "pylon_engineer", "long_barrel")
	var shown := banner.starter_mark() as AtlasTexture
	var picked := PartCard.for_id("long_barrel").mark as AtlasTexture
	_report("the selected picture confirms in the stage badge without growing the heading", shown != null
		and shown.atlas == picked.atlas and shown.region == picked.region and banner.extent() == old_size
		and banner.drawn_words() == heading and not heading.is_empty(), str(heading))
	_report("the selected part raises no card of its own: the stage badge confirms it",
		not _game.hud.part_name.visible and kit.view.card.is_empty() and not key in gate.waiting(),
		"part %s, showing %s, waiting %s" % [_game.hud.part_name.text, gate.showing(), gate.waiting()])
	lessons.step(lessons.DRIVE_LEAD)
	gate.step(gate.FIND_HOLD)
	kit.advance(0.01)
	_report("and none slips in between Drive and the crew's first frame",
		not lessons.drive_leads() and crew.playing and kit.view.card.is_empty(), "crew %s %.3f, showing %s" % [crew.playing, crew.clock, gate.showing()])
	_report("a first run's opening has no ticket and holds the card for nothing", not crew.reading() and not gate.holds("flourish"), "showing '%s'" % gate.showing())
	crew.stop_all()
	gate.step(gate.FIND_HOLD)
	kit.advance(0.01)
	_report("nor after the crew finishes", kit.view.card.is_empty() and not _game.presentation.banner.has_queued("part:long_barrel"),
		"showing %s, waiting %s" % [gate.showing(), gate.waiting()])
	banner.show_stage(_game.ctx.stages, _game.run.stage, Color.WHITE, "")
	_report("the next heading clears the fitted badge", banner.starter_mark() == null, str(banner.drawn_words()))
	lessons.new_run()
