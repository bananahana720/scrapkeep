# smoke: fixed-fps=60
extends SceneTree

# A rack names the one piece the ball is heading for before the hit, with its price, the purse and the key that buys it, and the ball says what it got right after it.
# The name comes at 25 m and goes at 29 m, never lies on a price light or on the ball, and says in at most five words what the piece does.
# The words at the ball are gone 1.2 s after the hit, also while a new kit is being shown.
# The piece itself flies from its hook onto the ball, over it and in the picture, and stays out of the picture's middle road.
# In a fight it does so without a word, half as high and a third smaller.
# The gift rack goes dark the moment its gift is taken.
# A price light is a cream cog, for amber is the goal's: one that is not covered yet is a smaller grey cog.
# PLANT --plant-amber-price -> [a price light is cream]
# A sign that sells says how much every buy at this rack adds to the next price.
# PLANT --plant-silent-rise -> [the sign names the rise the next buy really brings]
# The paid sign is there again in the last metres, where the player decides.
# PLANT --plant-hidden-late -> [a paid piece: its sign is there again right before the buy]
# The goal's hanging lamp is told where the sign stands, and that it is gone.
# PLANT --plant-lamp-unaware -> [the goal's lamp knows where the sign stands]
# PLANT --plant-round-price -> [a price light is a cog]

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
const Palette := preload("res://src/core/palette.gd")
const SignMeshes := preload("res://src/core/sign_meshes.gd")
const T := preload("res://tests/support/t.gd")

const AT := Vector2(-62.0, -70.0)
const APPROACH := 22.0
const SPEED := 24.0
const ANSWER_S := 0.3
# The ball is right in front of the piece.
const KEY_AT := 2.0
# The ball hides the sign on the way in. This near, where the player decides, it is there again.
const LATE_M := 2.6
const KEY_WELL_BEFORE_M := 15.0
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
var _key_seen := false
var _key_from := 0.0
var _seen_late := false
var _since := -1
# Ticks on which the lamp knew the place of a sign that was up, and on which it was wrong.
var _told := Vector2i.ZERO
var _sign_was := Rect2()
var _up_for := 0
var _frame := -1
var _piece: Node3D
var _way := []
# How high over the ball and how big the piece rides, for each roll.
var _ride := {}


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
				_judge_lights()
				_judge_rise()
				_start_roll("shop")
		"shop":
			if _roll_done():
				_judge_roll("a paid piece")
				_t.check("a paid piece: its sign is there again right before the buy", _seen_late)
				_t.check("the goal's lamp knows where the sign stands", _told.x > 10 and _told.y == 0, "%d frames right, %d wrong" % [_told.x, _told.y])
				_start_roll("fight")
		"fight":
			if _roll_done():
				_judge_way("a piece won in a fight")
				var calm: Vector2 = _ride.get("shop", Vector2.ONE)
				var tight: Vector2 = _ride.get("fight", Vector2.ONE * INF)
				_t.check("in a fight it rides half as high and a third smaller", absf(tight.x / calm.x - 0.5) < 0.03 and absf(tight.y / calm.y - 0.67) < 0.03, "%s, calm %s" % [tight, calm])
				_game.ctx.screen_busy.fight_over()
				_start_roll("gift")
		"gift":
			if _roll_done():
				_judge_roll("a gift")
				var lit: Array = _rack.hooks.map(func(hook) -> int: return hook.lit)
				_t.eq("what winds up unhad shines no more", lit, [0, 0, 0])
				_t.check("and is named no more", _racks.ahead().is_empty(), str(_racks.ahead()))
				_t.check("nor does it hang in sight out of reach", _rack.hooks.all(func(hook) -> bool: return not hook.visible or hook.part == null))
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
		# Five metres before the rack the middle piece is nearer, but the ball turns to the one beside it.
		_named(from.call(30.0), -way)
		var turning := Vector3(first, 0.0, 6.0).normalized() * SPEED
		_t.eq("%s: the sign names the piece the ball turns to" % kind, _named(from.call(5.0, first * 0.4), turning), 0)
		_t.check("%s: and the key takes that one, not the nearest" % kind, _racks.on_the_key() == _rack.hooks[0].row, str(_racks.on_the_key().get("id")))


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
	var name_rect := Rect2(100.0, 100.0, 280.0, 56.0)
	var ball := Vector2(80.0, 80.0)
	var room := func(gap: float, was: bool) -> bool: return RackName.on_ball(name_rect, Rect2(Vector2(200.0, 156.0 + gap), ball), was)
	_judge_aside(name_rect)
	_t.eq("a name goes at the ball and comes back with clear room only", [room.call(-20.0, false), room.call(3.0, false), room.call(15.0, false), room.call(15.0, true), room.call(40.0, true)],
		[true, true, false, true, false])


# Another name comes over this one from the right, a pixel at a time, and goes back: how far this one moves each time.
func _judge_aside(name_rect: Rect2) -> void:
	var space := Rect2(0.0, 0.0, 1280.0, 720.0)
	var moved := func(left: float, was: float) -> float:
		var others: Array[Rect2] = [Rect2(left, 120.0, 200.0, 40.0)]
		return RackName.aside(name_rect, others, space, was)
	_t.eq("a name stays on its beam beside another", moved.call(name_rect.end.x + RackName.GAP, 0.0), 0.0)
	_t.eq("where the two meet it moves until they are apart", moved.call(name_rect.end.x - 28.0, 0.0), -28.0 - RackName.GAP)
	var was := 0.0
	var jumps := 0
	var lost := []
	for left in range(400, 200, -1) + range(200, 400):
		var now: float = moved.call(float(left), was)
		jumps += int(not is_inf(now) and not is_inf(was) and absf(now - was) > 1.5)
		if is_inf(now) != is_inf(was):
			lost.append(left)
		was = now
	_t.check("it slides without a jump, at the edge of the picture it goes", jumps == 0 and lost.size() == 2 and lost[1] >= lost[0] and was == 0.0, "%d jumps, gone and back at %s, last %s" % [jumps, lost, was])
	var both: Array[Rect2] = [Rect2(-150.0, 120.0, 240.0, 40.0), Rect2(300.0, 120.0, 300.0, 40.0)]
	_t.eq("between two names without room it goes", RackName.aside(name_rect, both, space, 0.0), INF)


# On a piece the purse covers in part, so that both kinds of light hang there.
func _judge_lights() -> void:
	_hang("shop")
	var dearest: int = _rack.hooks.map(func(hook) -> int: return _rack.price(hook.row)).max()
	_game.run.cogs = dearest * 3 / 5 + 1
	_named(_foot() + Vector3(0.0, 1.05, -20.0), Vector3.BACK * SPEED)
	var full := []
	var part := []
	for hook in _rack.hooks:
		for i in hook.holes.size():
			var hole: MeshInstance3D = hook.holes[i]
			if T.plant_active("--plant-amber-price"):
				hole.material_override = Palette.solid(Palette.AMBER, 1.2, false)
			if T.plant_active("--plant-round-price"):
				hole.mesh = CylinderMesh.new()
			(full if i < hook.lit else part).append(hole)
	_t.check("both kinds of price light hang there", not full.is_empty() and not part.is_empty(), "%d covered, %d not" % [full.size(), part.size()])
	var paint := func(hole: MeshInstance3D) -> Color: return (hole.material_override as StandardMaterial3D).albedo_color
	_t.check("a price light is cream", full.all(func(hole) -> bool: return paint.call(hole).is_equal_approx(Palette.LEDGER_CREAM)), str(full.map(paint)))
	_t.check("one not covered yet is grey and smaller", part.all(func(hole) -> bool: return paint.call(hole).is_equal_approx(Palette.SLATE) and hole.scale.x < full[0].scale.x), str(part.map(paint)))
	_t.check("a price light is a cog", (full + part).all(func(hole) -> bool: return hole.mesh == SignMeshes.plate("cog", HookRacks.HOLE_R * 2.0)))


# The sign names the rise, and the next price is just that much higher.
func _judge_rise() -> void:
	_hang("shop")
	var row: Dictionary = _rack.hooks[1].row
	var said := []
	var real := []
	for buys in 3:
		_rack.purchases = buys
		var before: int = _rack.price(row)
		said.append(0 if T.plant_active("--plant-silent-rise") else _rack.rise(row))
		_rack.purchases = buys + 1
		real.append(roundi((float(_rack.price(row)) / before - 1.0) * 100.0))
	_t.eq("the sign names the rise the next buy really brings", said, real)
	_rack.purchases = 0
	_rack.spared = 1
	_t.eq("a buy that makes nothing dearer says nothing", _rack.rise(row), 0)
	_t.eq("a gift and a dear piece never do", ["gift", "dear"].map(func(kind: String) -> int: return _rack.rise({"kind": kind, "id": "", "tier": 3})), [0, 0])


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
	_key_seen = false
	_seen_late = false
	_since = -1
	_sold = _racks.sold
	_piece = _rack.hooks[1].part
	_way.clear()
	if kind == "fight":
		_game.events.fight_phase_changed.emit("a_warden", 1, 1)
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
	_ask_the_lamp()
	if _phase == "gift" and _racks.sold == _sold:
		_put_the_ball_under(plate)
	if _racks.sold == _sold:
		var lines: Array = [_want["name"], _want["effect"]]
		lines.append("Free" if _phase == "gift" else "%d cogs, next +60%%, you have %d" % [_rack.price(_rack.hooks[1].row), _game.run.cogs])
		_seen_before = _seen_before or plate.visible and Array(plate.shown_lines()) == lines
		if not _key_seen and plate.visible and plate.keycap != "":
			_key_seen = true
			_key_from = AT.y - _game.player.shown_position().z
		var left: float = AT.y - _game.player.shown_position().z
		_seen_late = _seen_late or left < LATE_M and plate.visible and not T.plant_active("--plant-hidden-late")
		if _game.player.shown_position().z > AT.y - KEY_AT:
			_source.press["mount_pressed"] = true
		return _wait > 3 * Engine.physics_ticks_per_second
	_since += 1
	if _since == 0:
		_t.check("%s: the rack names it no more from the tick of the hit" % _phase, _racks.ahead().is_empty(), str(_racks.ahead().get("row")))
	_watch()
	if _since == roundi(ANSWER_S * Engine.physics_ticks_per_second):
		if _phase == "fight":
			_t.eq("in a fight no word comes up at the ball", Array(_game.hud.part_name.drawn_words()), [])
		else:
			_judge_answer("a paid piece" if _phase == "shop" else "a gift")
	if _since == 1:
		_game.hud.begin_kit_confirmation(_want["mark"])
	return _since >= roundi(GONE_S * Engine.physics_ticks_per_second) + 1


# The lamp hears of the sign one frame late: it knows the place of now or of the frame before.
func _ask_the_lamp() -> void:
	if Engine.get_process_frames() == _frame:
		return
	_frame = Engine.get_process_frames()
	var was := _sign_was
	var sign_at: Rect2 = _game.hud.rack_name.rect()
	_sign_was = sign_at
	_up_for = maxi(1, _up_for + 1) if sign_at.has_area() else mini(-1, _up_for - 1)
	if absi(_up_for) < 3:
		return
	var heard: Array[Rect2] = _game.hud.edge_markers.name_rects
	if T.plant_active("--plant-lamp-unaware"):
		heard = []
	var right := heard.size() == 1 and (heard[0] == sign_at or heard[0] == was) if _up_for > 0 else heard.is_empty()
	_told += Vector2i(int(right and _up_for > 0), int(not right))


# Where the won piece is, as the player sees it: [far from the ball in metres, over the ball in the picture, in the picture,
# clear of the name at the ball, a name is up anywhere].
func _watch() -> void:
	if not is_instance_valid(_piece) or _piece.is_queued_for_deletion():
		return
	var cam: Camera3D = _game.camera.cam
	var ball: Vector3 = _game.player.ball_position()
	var at := _piece.global_position
	var seen := cam.unproject_position(at)
	if _since == roundi(0.4 * Engine.physics_ticks_per_second):
		_ride[_phase] = Vector2(at.y - ball.y, _piece.scale.x)
	_way.append([at.distance_to(ball), seen.y < cam.unproject_position(ball).y, not cam.is_position_behind(at) and get_root().get_visible_rect().has_point(seen),
		not _game.hud.part_name.rect().has_point(seen), int(_game.hud.part_name.speaks()) + int(_game.hud.rack_name.plate.visible)])


func _judge_way(what: String) -> void:
	var ticks: float = Engine.physics_ticks_per_second
	var early := _way.slice(0, roundi(0.6 * _way.size()))
	_t.check("%s flies from its hook for half a second and more" % what, _way.size() >= 0.5 * ticks and _way.size() <= GONE_S * ticks, "%d ticks" % _way.size())
	_t.check("%s is over the ball and in the picture on the way" % what, not early.is_empty() and early.all(func(at: Array) -> bool: return at[1] and at[2]), str(early.filter(func(at: Array) -> bool: return not at[1] or not at[2]).size()))
	_t.check("%s is not behind its own name" % what, early.all(func(at: Array) -> bool: return at[3]), "%d ticks" % early.filter(func(at: Array) -> bool: return not at[3]).size())
	_t.check("%s is seen before it is named, and named in one place" % what, _way.slice(2, roundi(0.15 * ticks)).all(func(at: Array) -> bool: return at[4] == 0) and _way.slice(2).all(func(at: Array) -> bool: return at[4] <= 1), str(_way.map(func(at: Array) -> int: return at[4])))
	_t.check("%s ends in the ball" % what, not _way.is_empty() and _way[-1][0] < 0.6, "%.2f m" % (_way[-1][0] if not _way.is_empty() else INF))
	_t.check("%s is gone then" % what, _racks.on_the_way().is_empty() and not is_instance_valid(_piece))


func _judge_roll(what: String) -> void:
	_judge_way(what)
	_t.check("%s: %.1f s after the hit the ball is clear again, new kit or not" % [what, GONE_S], _sold != _racks.sold and _game.hud.kit_confirming() and not _game.hud.part_name.visible,
		"sold %s, kit shown %s, words %s" % [_sold != _racks.sold, _game.hud.kit_confirming(), _game.hud.part_name.drawn_words()])


# As when the player looks up from low down: the ball is drawn where the name stands.
func _put_the_ball_under(plate) -> void:
	var names = _game.hud.rack_name
	if _wait == 10:
		_t.check("the gift is named on the way in", plate.visible)
		_t.check("it keeps off the drawn ball", names.ball_box == _game.hud.ball_rect)
		var over: Rect2 = names.rect()
		names.ball_box = func() -> Rect2: return over
	elif _wait == 18:
		_t.check("a name that would lie on the ball gives way", not plate.visible)
		names.ball_box = _game.hud.ball_rect
	elif _wait == 26:
		_t.check("and is back once the ball is clear of it", plate.visible)


func _judge_answer(what: String) -> void:
	_t.check("%s: the sign shows the key" % what, _key_seen)
	if _phase == "gift":
		_t.check("a gift has its key well before the ball is there", _key_from >= KEY_WELL_BEFORE_M, "%.1f m" % _key_from)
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
