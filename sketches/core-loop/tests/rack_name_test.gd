extends SceneTree

# A rack names the one piece the ball is heading for before the hit, and the ball says what it got right after it.
# The name comes at 25 m and goes at 29 m, never lies on a price light, and says in at most five words what the piece does.
# The words at the ball are gone 1.2 s after the hit, also while a new kit is being shown.
# The gift rack goes dark the moment its gift is taken.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const Items := preload("res://src/build/items.gd")
const Parts := preload("res://src/build/parts.gd")
const RackName := preload("res://src/ui/rack_name.gd")
const RackWords := preload("res://src/ui/rack_words.gd")
const Relics := preload("res://src/build/relics.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const T := preload("res://tests/support/t.gd")

const AT := Vector2(-62.0, -70.0)
const APPROACH := 22.0
const SPEED := 24.0
const ANSWER_S := 0.3
const GONE_S := 1.2
const VIEW := Vector2(1280.0, 720.0)

var _t := T.new("rack_name_test")
var _game
var _racks
var _rack
var _source := Intent.Scripted.new()
var _phase := "boot"
var _wait := 0
var _want := {}
var _seen_before := false
var _sold := 0
var _since := -1


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_wait += 1
	match _phase:
		"boot":
			_game.ctx.calm = true
			_game.player.source = _source
			_game.flow.press_start()
			_game.flow.choose_class(0)
			_racks = _game.build.racks
			_next("settle")
		"settle":
			if _wait == 20:
				_judge_words()
				_judge_heading()
				_judge_spot()
				_start_roll("shop")
		"shop":
			if _roll_done():
				_judge_roll("a paid piece")
				_start_roll("gift")
		"gift":
			if _roll_done():
				_judge_roll("a gift")
				var lit: Array = _rack.hooks.map(func(hook) -> int: return hook.lit)
				_t.eq("what winds up unhad shines no more", lit, [0, 0, 0])
				_t.check("and is named no more", _racks.ahead().is_empty(), str(_racks.ahead()))
				quit(_t.verdict())
				return true
	return false


func _next(phase: String) -> void:
	_phase = phase
	_wait = 0


func _foot() -> Vector3:
	return _game.ctx.terrain.drop_point(AT.x, AT.y, 0.0)


func _judge_words() -> void:
	var ids := {}
	for pilot: String in StartPicks.LISTS:
		for id: String in StartPicks.ids_for(pilot):
			ids[id] = true
		for stage in range(1, 7):
			for id: String in Parts.offer_pool(pilot, Parts.source_rarities("fabricator", stage)):
				ids[id] = true
	for id: String in Items.CELLS:
		ids[id] = true
	for id: String in Relics.all_ids():
		ids[Relics.part_of(id)] = true
	ids[""] = true
	var bad: Array = []
	for id: String in ids:
		var words := RackWords.of({"id": id})
		var count: int = words["effect"].split(" ", false).size()
		if words["name"] == "" or count < 1 or count > 5 or words["mark"] == null:
			bad.append([id, words["name"], words["effect"], words["mark"] != null])
	_t.check("every piece a rack can hang has a name, a mark and one to five words", ids.size() > 100 and bad.is_empty(), "%d pieces, bad: %s" % [ids.size(), bad])
	var idle: Array = RackWords.SHORT.keys().filter(func(id: String) -> bool: return not Parts.has(id))
	_t.check("no short line is written for a part that is gone", idle.is_empty(), str(idle))


func _named(ball: Vector3, way: Vector3) -> int:
	_racks.step(ball, way, 0.0)
	var what: Dictionary = _racks.ahead()
	return -1 if what.is_empty() else _rack.hooks.map(func(hook) -> Dictionary: return hook.row).find(what["row"])


func _judge_heading() -> void:
	var at := _foot()
	for kind in ["shop", "gift"]:
		_hang(kind)
		var way := Vector3.BACK * SPEED
		var from := func(m: float, aside := 0.0) -> Vector3: return at + Vector3(aside, 1.05, -m)
		var got := [_named(from.call(30.0), way), _named(from.call(24.0), way), _named(from.call(27.0), way), _named(from.call(30.0), way), _named(from.call(27.0), way)]
		_t.eq("%s: named from 25 m, kept to 29 m" % kind, got, [-1, 1, 1, -1, -1])
		var first: float = _rack.to_global(Vector3(_rack.hooks[0].position.x, 0.0, 0.0)).x - at.x
		_t.eq("%s: the piece on the ball's own line" % kind, _named(from.call(20.0, first), way), 0)
		_t.eq("%s: a small weave does not change the name" % kind, _named(from.call(20.0, first * 0.4), way), 0)
		_t.eq("%s: a real turn does" % kind, _named(from.call(20.0), way), 1)
		_t.eq("%s: rolling away names nothing" % kind, _named(from.call(20.0), -way), -1)


# The name stands clear of all five lights of its piece from the farthest place to the nearest, at a rack and beside the gates.
func _judge_spot() -> void:
	_hang("shop")
	var cam := Camera3D.new()
	cam.fov = 70.0
	root.add_child(cam)
	cam.make_current()
	var space := Rect2(0.0, VIEW.y * 0.14, VIEW.x, VIEW.y * 0.72)
	var hook = _rack.hooks[1]
	_named(_foot() + Vector3(0.0, 1.05, -20.0), Vector3.BACK * SPEED)
	var points: Dictionary = _racks.ahead()
	var extent := Vector2(280.0, 56.0)
	for sign_of in ["a rack", "the gates"]:
		var under := false
		var on_lights: Array = []
		var turns := 0
		for step in 60:
			var m := 40.0 - step * 0.5
			cam.global_position = _rack.global_position - Vector3.BACK * m + Vector3.UP * 5.0
			cam.look_at(_rack.global_position + Vector3.UP * 2.0)
			var lights := Rect2()
			for hole: Node3D in hook.holes:
				var spot := Rect2(cam.unproject_position(hole.global_position), Vector2.ZERO)
				lights = spot if lights == Rect2() else lights.merge(spot)
			var top := cam.unproject_position(points["top"])
			var low := cam.unproject_position(points["low"])
			var name_rect: Rect2
			var was := under
			if sign_of == "a rack":
				var spot := RackName.stand(top, low, extent, space, under)
				under = spot["under"]
				name_rect = spot["rect"]
			else:
				var got: Dictionary = RewardGates.fit_names([{"index": RewardGates.BESIDE, "col": top, "low": low, "dist": m, "over": true,
					"was_shown": true, "was_detail": true, "was_rows": 1, "was_above": not under,
					"w1": extent.x, "w2": extent.x, "h1": 34.0, "h2": 60.0, "dw": extent.x, "dh": 22.0}], space)[0]
				under = not got["above"]
				name_rect = got["rect"]
			turns += int(was != under)
			if name_rect.intersects(lights.grow(2.0)):
				on_lights.append(m)
		_t.check("%s: no name lies on a price light" % sign_of, on_lights.is_empty(), "covered at %s m" % str(on_lights))
		_t.check("%s: the name moves from the beam down once" % sign_of, under and turns == 1, "%d moves" % turns)
	cam.queue_free()
	_game.camera.cam.make_current()


func _hang(kind: String) -> void:
	_racks.clear()
	var run = _game.run
	run.start_pick = {"options": ["hot_rivets", "cogs", "core"], "taken": "" if kind == "gift" else "cogs", "rerolls_left": 0}
	run.hp = run.max_hp * 0.4
	run.cogs = 5000
	_rack = _racks.hang_gift(_foot(), Vector3.BACK, 1) if kind == "gift" else _racks.hang_shop(_foot(), Vector3.BACK, 1)


func _start_roll(kind: String) -> void:
	_hang(kind)
	_want = RackWords.of(_rack.hooks[1].row)
	_seen_before = false
	_since = -1
	_sold = _racks.sold
	_game.hud.part_name.clear()
	_game.hud.begin_kit_confirmation(null)
	var start: Vector3 = _game.ctx.terrain.drop_point(AT.x, AT.y - APPROACH, 1.05)
	_game.player.reset_to(start, Vector3.BACK * SPEED)
	_game.player.body().global_position = start
	_game.camera.snap(Vector3.BACK)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	_next(kind)


func _roll_done() -> bool:
	_game.run.since_damage = 0.0
	var plate = _game.hud.rack_name.plate
	if _racks.sold == _sold:
		_seen_before = _seen_before or plate.visible and Array(plate.shown_lines()) == [_want["name"], _want["effect"]]
		return _wait > 3 * Engine.physics_ticks_per_second
	_since += 1
	if _since == roundi(ANSWER_S * Engine.physics_ticks_per_second):
		_judge_answer("a paid piece" if _phase == "shop" else "a gift")
	if _since == 1:
		_game.hud.begin_kit_confirmation(_want["mark"])
	return _since >= roundi(GONE_S * Engine.physics_ticks_per_second) + 1


func _judge_roll(what: String) -> void:
	_t.check("%s: %.1f s after the hit the ball is clear again, new kit or not" % [what, GONE_S], _sold != _racks.sold and _game.hud.kit_confirming() and not _game.hud.part_name.visible,
		"sold %s, kit shown %s, words %s" % [_sold != _racks.sold, _game.hud.kit_confirming(), _game.hud.part_name.drawn_words()])


func _judge_answer(what: String) -> void:
	_t.check("%s is named before the hit" % what, _seen_before, str(_want))
	var name_plate = _game.hud.part_name
	_t.eq("%s: name and effect stand at the ball %.1f s after the hit" % [what, ANSWER_S], Array(name_plate.drawn_words()) if name_plate.visible else [], [_want["name"], _want["effect"]])
	var ball: Vector2 = _game.camera.cam.unproject_position(_game.player.shown_position())
	var off: float = absf(name_plate.rect().get_center().x - ball.x)
	_t.check("%s: with its mark, right over the ball" % what, name_plate.recipe_marks().map(_picture) == [_picture(_want["mark"])] and off < 60.0 and name_plate.rect().end.y < ball.y,
		"%s, %.0f px aside, plate down to %.0f, ball at %.0f" % [_want["name"], off, name_plate.rect().end.y, ball.y])


# A mark is cut fresh from its sheet each time, so two of the same are told by where they were cut.
func _picture(mark: Texture2D) -> Array:
	return [mark.atlas, mark.region] if mark is AtlasTexture else [mark]
