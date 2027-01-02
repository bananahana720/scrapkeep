extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RingRows := preload("res://src/core/ring_rows.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const Relics := preload("res://src/build/relics.gd")
const RelicShapes := preload("res://src/build/relic_shapes.gd")
const PartShapes := preload("res://src/build/part_shapes.gd")
const Parts := preload("res://src/build/parts.gd")
const RunState := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")
const Util := preload("res://tools/alpha_gate/probe_util.gd")

# PLANT --plant-hit-buys -> [60Hz through], [90Hz through], [120Hz through]
# Rolls the ball through one hook at 60, 90 and 120 Hz and prints one measured row per case: the speed in the last
# step before the hook, at least 24 m/s, and the speed behind it. A hit never leaves slower than it came, bought or not,
# and never leaves on another heading than the bare roll.
# Nothing but the hook may change the roll: the park's crews, gusts and passing machines stand still, and the view, which
# the push follows, keeps the heading it starts with.
# "bare" is the same roll without a rack: rolling past a rack may not differ from it.
# "through" rolls through a piece the purse could pay for without touching a key: nothing is bought. In the other cases with a
# price the use key goes down once under the hook, "early" 6 m before it, where the piece is not hit at all.
# Also: price on the tag is the price paid, the second buy costs 1.6 times as much, too poor changes nothing,
# the second pocket hangs in every other park until it is bought, and a run that is closed and opened keeps both sides of that,
# rolling past or through costs nothing, a whole ball finds a charge cell where a hurt one finds the repair, a buy hands in ledger leaves,
# the unlocks and orders that spoke of the old shelves act on the racks, a full place on the hook swaps, a free one beside it takes nothing away, a gift is free, waits for the use key like the rest and
# shuts the other two, and a ball that only rolls through it leaves it hanging.

const SPEED := 24.0
const START := 24.9
const HITS := ["through", "buy", "poor", "repair", "swap", "beside", "dear", "gift through", "gift"]
const RATES := [60, 90, 120]
const CASES := ["bare", "through", "early", "buy", "poor", "repair", "swap", "beside", "dear", "gift through", "gift", "past"]
const AT := Vector2(-62.0, -70.0)
const APPROACH := 14.0
# A dear piece is for sale only once it has hung a while. The ball stands this far off until then.
const OUT_OF_REACH := 40.0
const SETTLE_S := 0.10
const PAST_SLACK := 0.05
const TURN_SLACK_DEG := 0.5
const NO_KEY := ["first", "bare", "through", "gift through", "past"]
# The ball has hit the piece here, and is not past it yet.
const KEY_AT := -1.5
const KEY_EARLY := -6.0
const OLD := "grapple_mut:hot_wire"
# Sits on the head of the hook and carries 15 health.
const STURDY := "ram_plow"

# A map whose only rack spot is where the test wants it.
class OneSpot:
	var ring_spots := []

	func _init(at: Vector3) -> void:
		ring_spots.append({"kind": HookRacks.LINE_SPOT, "at": Vector2(at.x, at.z), "facing": Vector3.BACK})

	func map_for(_stage: int) -> OneSpot:
		return self


var _game
var _racks
var _source := Intent.Scripted.new()
var _failures := 0
var _cases: Array = []
var _idx := 0
var _phase := "boot"
var _wait := 0
var _ticks := 0
var _rack
var _hook
var _price := 0
var _cogs := 0
var _hp := 0.0
var _parts: Array = []
var _bare := {}
var _bare_way := {}
var _before := 0.0
var _start := Vector3.ZERO
var _stand := Vector3.ZERO
var _heard: Array = []
var _swap := ""
var _other := ""
var _pressed := false


func _initialize() -> void:
	# The first roll after the start differs from its own repeats, so it is shown and not counted.
	_cases.append({"hz": RATES[0], "kind": "first"})
	for hz in RATES:
		for kind in CASES:
			_cases.append({"hz": hz, "kind": kind})
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_ticks += 1
	if _ticks > 120 * 90:
		_report("timeout", false, "stalled at case %d phase %s" % [_idx, _phase])
		return _finish()
	match _phase:
		"boot":
			_game.ctx.calm = true
			_game.player.source = _source
			_game.flow.press_start()
			_game.flow.choose_class(0)
			_racks = _game.build.racks
			_game.world.set_physics_process(false)
			_game.flow.set_physics_process(false)
			_game.camera.set_process(false)
			_game.camera.set_physics_process(false)
			_game.events.world_fact.connect(_on_fact)
			_swap = _place_mate(OLD, true)
			_other = _place_mate(OLD, false)
			_phase = "settle"
		"settle":
			_wait += 1
			if _wait == 10:
				_start_next()
		"hang":
			_wait += 1
			_game.player.reset_to(_stand)
			if _hook.open and _hook.hoist <= 0.0:
				_report("%dHz dear piece hangs its wait first" % Engine.physics_ticks_per_second,
					_wait >= floori(HookRacks.DEAR_WAIT_S * Engine.physics_ticks_per_second), "for sale after %d ticks" % _wait)
				_roll()
		"roll":
			_game.run.since_damage = 0.0
			if _along() < -HookRacks.Tuning.RADIUS - HookRacks.PART_REACH:
				_before = _planar()
			var kind := String(_cases[_idx]["kind"])
			if not _pressed and kind not in NO_KEY and _along() > (KEY_EARLY if kind == "early" else KEY_AT):
				_pressed = true
				_source.press["mount_pressed"] = true
			if T.plant_active("--plant-hit-buys") and kind == "through" and _along() > KEY_AT:
				_racks.buy()
			if _along() > 2.5:
				_phase = "after"
				_wait = 0
		"after":
			_game.run.since_damage = 0.0
			_wait += 1
			if _wait >= maxi(2, roundi(SETTLE_S * Engine.physics_ticks_per_second)):
				_judge()
				_idx += 1
				if _idx < _cases.size():
					_start_next()
				else:
					_start_turn()
		"turn":
			_wait += 1
			if _wait == Engine.physics_ticks_per_second * 2:
				_judge_turn()
				_judge_tags()
				_judge_shapes()
				_judge_slope()
				_judge_trade()
				return _finish()
	return false


# The scraper that travels the pipes tells of itself whatever the ball does.
func _on_fact(kind: String, _at: Vector3) -> void:
	if not kind.begins_with("pig_"):
		_heard.append(kind)


func _place_mate(id: String, same: bool) -> String:
	var rows: Dictionary = HookRacks.Parts.GRAPPLE_MUTATIONS
	var mine: Dictionary = rows[HookRacks.Parts.grapple_mutation_id_of(id)]
	for mut in rows:
		if rows[mut]["part_id"] != id and (rows[mut]["swaps"] == mine["swaps"]) == same:
			return rows[mut]["part_id"]
	return ""


func _start_next() -> void:
	var c: Dictionary = _cases[_idx]
	var kind := String(c["kind"])
	Engine.physics_ticks_per_second = int(c["hz"])
	_game.build.scrap.clear()
	_game.build.gates.close()
	_racks.clear()
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	var run = _game.run
	for id in run.parts.duplicate():
		run.remove_part(id)
	var at: Vector3 = _game.ctx.terrain.drop_point(AT.x, AT.y, 0.0)
	var facing := Vector3(0.0, 0.0, 1.0)
	_rack = null
	_hook = null
	match kind:
		"first", "bare":
			pass
		"dear":
			_rack = _racks.hang_dear(at, facing, "hot_rivets", 1)
			_hook = _rack.hooks[0]
		"gift", "gift through":
			run.start_pick = {"options": ["hot_rivets", "cogs", "core"], "taken": "", "rerolls_left": 0}
			_rack = _racks.hang_gift(at, facing, 1)
			_hook = _rack.hooks[0]
		_:
			_rack = _racks.hang_shop(at, facing, 1)
			_hook = _rack.hooks[2 if kind == "repair" else 0]
	if kind in ["swap", "beside"]:
		run.add_part(OLD, "test")
		_hook.ware.id = _swap if kind == "swap" else _other
	run.hp = run.max_hp * 0.4
	_price = _rack.price(_hook.ware) if _rack != null else 0
	run.cogs = maxi(0, _price - 1) if kind == "poor" else _price + 25
	_cogs = run.cogs
	_hp = run.hp
	_parts = run.parts.duplicate()
	_heard.clear()
	_pressed = false
	# The hook under test hangs on the lane. "past" rolls through the gap beside it.
	var lane := at
	if _rack != null:
		var off: Vector3 = _rack.to_global(Vector3(_hook.position.x, 0.0, 0.0)) - at
		if kind == "past":
			off += _rack.global_basis.x * HookRacks.HOOK_GAP * 0.5
		_rack.global_position = at - Vector3(off.x, 0.0, off.z)
	_start = _game.ctx.terrain.drop_point(lane.x, lane.z - APPROACH, 1.05)
	if kind == "dear":
		_stand = _game.ctx.terrain.drop_point(lane.x, lane.z - OUT_OF_REACH, 1.05)
		_source.hold = {}
		_wait = 0
		_phase = "hang"
		return
	_roll()


func _roll() -> void:
	var facing := Vector3(0.0, 0.0, 1.0)
	_game.player.reset_to(_start, facing * START)
	_game.player.body().global_position = _start
	_game.camera.snap(facing)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	_phase = "roll"


# The first rack a run reaches shows the gift alone. Once it is taken the paid pieces hang on the same rack.
func _start_turn() -> void:
	Engine.physics_ticks_per_second = 90
	_racks.clear()
	var at: Vector3 = _game.ctx.terrain.drop_point(AT.x, AT.y, 0.0)
	_game.run.start_pick = {"options": ["hot_rivets", "cogs", "core"], "taken": "", "rerolls_left": 0}
	for _twice in 2:
		_game.run.hold_in_start_pick("double_feed")
	_report("a park can hold one part ready among the three", _game.run.start_pick_options() == ["hot_rivets", "cogs", "double_feed"], str(_game.run.start_pick_options()))
	_rack = _racks.hang_gift(at, Vector3(0.0, 0.0, 1.0), 1)
	_rack.sells_next = true
	var alone: bool = _racks.racks.size() == 1 and _racks.gift_waits() \
		and _rack.hooks.all(func(hook) -> bool: return hook.ware.kind == HookRacks.Ware.Kind.GIFT)
	_report("the gift hangs alone first", alone, str(_rack.hooks.map(func(hook: HookRacks.Hook) -> String: return hook.ware.word())))
	_game.player.reset_to(at + Vector3(0.0, 1.05, 20.0))
	_source.hold = {}
	_game.run.cogs = 0
	_racks.step(at + Vector3(0.0, 1.05, 20.0), Vector3.ZERO, 0.0)
	var free: bool = _game.run.cogs == 0 and _rack.hooks.all(func(hook) -> bool: return hook.lit == HookRacks.HOLES)
	_report("an empty purse lights every hole of a gift", free, "purse %d, lit %s" % [_game.run.cogs, _rack.hooks.map(func(hook) -> int: return hook.lit)])
	var sizes: Array = _rack.hooks.filter(func(hook) -> bool: return hook.ware.id != "cogs").map(func(hook) -> float: return snappedf(_longest(hook.part.get_child(0)) * hook.part.get_child(0).scale.x, 0.01))
	_report("a small part hangs as big as a large one", sizes == [HookRacks.PART_M, HookRacks.PART_M], str(sizes))
	_game.run.take_start_pick(2)
	_wait = 0
	_phase = "turn"


func _longest(part: Node3D) -> float:
	var box := AABB()
	for mesh: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false) + ([part] if part is MeshInstance3D else []):
		var own: AABB = part.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		box = own if box.size == Vector3.ZERO else box.merge(own)
	return box.get_longest_axis_size()


func _judge_turn() -> void:
	var kinds: Array = _racks.racks[0].hooks.map(func(hook: HookRacks.Hook) -> String: return hook.ware.word()) if _racks.racks.size() == 1 else []
	_report("the held part is on the ball", "double_feed" in _game.run.parts, str(_game.run.parts))
	var down: bool = not kinds.is_empty() and _racks.racks[0].hooks.all(func(hook) -> bool: return not hook.open or hook.hoist <= 0.0)
	_report("then the paid pieces come down on the same rack", kinds == ["part", "part", "repair"] and down and not _racks.gift_waits(), str(kinds))


# A tag says before the hit what the hit does to the ball: which part flies out, and that health goes down. Never the reverse.
func _judge_tags() -> void:
	var parts = HookRacks.Parts
	var run = _game.run
	for id in run.parts.duplicate():
		run.remove_part(id)
	run.add_part(OLD, "test")
	var ids: Array = parts.GRAPPLE_MUTATIONS.values().map(func(row: Dictionary) -> String: return row["part_id"])
	ids.append_array(parts.offer_pool(run.class_id(), ["common", "rare"]))
	var stout: Array = ids.filter(func(id: String) -> bool: return parts.def(id).max_hp_bonus > 0.0)
	var cases := {"a full place shows the part that flies out": _swap, "a free place shows none": _other}
	cases["more health shows no heart"] = stout[0]
	cases["less health shows a heart and a step down"] = "grapple_mut:dragnet_siphon"
	for name: String in cases:
		if name.begins_with("less"):
			run.remove_part(OLD)
			run.add_part(STURDY, "test")
		var full: String = run.parts[0]
		_game.build.recompute()
		_racks.clear()
		var rack = _racks.hang_shop(_game.ctx.terrain.drop_point(AT.x, AT.y, 0.0), Vector3(0.0, 0.0, 1.0), 1)
		var hook = rack.hooks[0]
		hook.ware = HookRacks.Ware.new(HookRacks.Ware.Kind.PART, cases[name])
		_racks.step(rack.global_position + Vector3(0.0, 1.05, 30.0), Vector3.ZERO, 0.0)
		var held: float = run.max_hp
		var signs: int = hook.signs.get_child_count()
		# With nothing to warn of, the one sign is the symbol of what the piece does.
		var symbol: bool = hook.signs.get_children().any(func(sign: Node) -> bool: return sign.name == parts.icon_of(cases[name]))
		var want := maxi(1, (2 if hook.old != "" else 0) + (2 if hook.health < -0.5 else 0))
		if hook.old != "":
			run.remove_part(hook.old)
		run.add_part(cases[name], "test")
		_game.build.recompute()
		var true_change: float = run.max_hp - held
		_report(name + ", and with nothing to warn of its symbol", hook.leaf.visible and symbol == (hook.old == "" and hook.health > -0.5), "%d signs, symbol %s" % [signs, symbol])
		_report(name, signs == want and (hook.old == full) == (cases[name] == _swap or name.begins_with("less")) and absf(true_change - hook.health) < 0.5 and name.begins_with("less") == (hook.health < 0.0),
			"%s: flies out '%s', health %+.0f promised, %+.0f true, %d signs" % [cases[name], hook.old, hook.health, true_change, signs])
		run.remove_part(cases[name])
		if OLD not in run.parts:
			run.add_part(OLD, "test")
	_game.build.recompute()
	var tier := func(id: String) -> int: return HookRacks.Fabricators.tier_of(id)
	var hung: Array = []
	for seed_step in 60:
		_game.run.run_seed += 1
		_game.run.run_seed_override = _game.run.run_seed
		_racks.clear()
		for hook in _racks.hang_shop(_game.ctx.terrain.drop_point(AT.x, AT.y, 0.0), Vector3(0.0, 0.0, 1.0), 1 + seed_step % 6).hooks:
			_racks.step(hook.global_position + Vector3(0.0, 0.0, 30.0), Vector3.ZERO, 0.0)
			if hook.old != "":
				hung.append([hook.ware.id, tier.call(hook.ware.id) >= tier.call(hook.old) or hook.health > 0.0])
	var twins: Array = []
	var stocks := {}
	var pairs := 0
	_report("two rarer pieces of one kind are one shape from the road", _racks.alike("tread_plating", "boost_coil") and not _racks.alike("tread_plating", "ram_plow"), "")
	run.hp = run.max_hp
	var cells := 0
	var pockets := [0, 0]
	var twice: Array = []
	var bare := 0
	for seed_step in 60:
		_game.run.run_seed += 1
		_game.run.run_seed_override = _game.run.run_seed
		_racks.clear()
		var shown: Array = _racks.hang_shop(_game.ctx.terrain.drop_point(AT.x, AT.y, 0.0), Vector3(0.0, 0.0, 1.0), 1 + seed_step % 6).hooks
		pairs += 1
		var pieces := shown.map(func(hook) -> String: return hook.ware.id)
		cells += int(pieces[2].begins_with("cell_"))
		pockets[0] += int(shown[2].ware.kind == HookRacks.Ware.Kind.POCKET)
		var looks := {}
		for hook in shown:
			looks[_look(hook.part)] = true
		stocks[pieces] = true
		if looks.size() < pieces.size():
			twins.append(pieces)
		var second: Array = _racks.hang_shop(_game.ctx.terrain.drop_point(AT.x + 60.0, AT.y, 0.0), Vector3(0.0, 0.0, 1.0), 1 + seed_step % 6).hooks
		var others := second.map(func(hook) -> String: return hook.ware.id)
		if others.slice(0, 2).any(func(id: String) -> bool: return id in pieces):
			twice.append([pieces, others])
		bare += int(others.has(""))
		pockets[1] += int(second[2].ware.kind == HookRacks.Ware.Kind.POCKET)
	_report("a second rack in the park sells other parts, and its third hook is not empty either", twice.is_empty() and bare == 0, "%d of 60 share a part, %d bare: %s" % [twice.size(), bare, str(twice.slice(0, 2))])
	_report("only one rack in a park sells the pocket", pockets == [30, 0], str(pockets))
	_report("two parts of one shape never hang side by side", stocks.size() > 30 and cells + pockets[0] == 60 and twins.is_empty(), "%d racks, %d different, %d with a cell, %d with the pocket, alike: %s" % [pairs, stocks.size(), cells, pockets[0], str(twins)])
	_game.run.run_seed_override = null
	_report("nothing worse hangs for a full place", not hung.is_empty() and hung.all(func(row: Array) -> bool: return row[1]), "%d swaps in 60 racks: %s" % [hung.size(), str(hung.slice(0, 4))])


# A dear piece with a shape of its own hangs as that shape, does not glow, and stays between the posts to the end of its swing.
func _judge_shapes() -> void:
	var stray: Array = RelicShapes.ids().filter(func(id: String) -> bool: return not Relics.has(id))
	_report("every shape belongs to a relic", stray.is_empty(), str(stray))
	var gifts := {}
	for pilot: String in HookRacks.StartPicks.LISTS:
		for id: String in HookRacks.StartPicks.ids_for(pilot):
			gifts[id] = true
	var plain: Array = gifts.keys().filter(func(id: String) -> bool: return PartShapes.look_of(id) != id)
	_report("every piece a gift rack can hold has a shape of its own", gifts.size() > 10 and plain.is_empty(), "%d pieces, without: %s" % [gifts.size(), plain])
	var lost: Array = PartShapes.ShopShapes.OWN.keys().filter(func(id: String) -> bool: return not Parts.has(id) or PartShapes.OWN.has(id))
	_report("every shop shape belongs to a part, and to one list only", lost.is_empty(), str(lost))
	var dull: Array = PartShapes.looks().filter(func(id: String) -> bool: return _glows(_racks.hung_mesh(id)) or _racks.hung_mesh(id).get_surface_count() > 4)
	var mat := StandardMaterial3D.new()
	var both := Node3D.new()
	PartShapes.Kit.box(both, Vector3.ONE, Vector3.ZERO, mat)
	PartShapes.Kit.slab(both, PackedVector2Array([Vector2.ZERO, Vector2(9.0, 0.0), Vector2(0.0, 9.0)]), 1.0, Vector3.ZERO, mat)
	var one: MeshInstance3D = PartShapes.Kit.weld(both)
	var reach := Array(one.mesh.get_faces()).map(func(at: Vector3) -> float: return at.x)
	_report("a plate welded to a box is still drawn", reach.max() > 8.0, "reaches %.1f of 9 m" % reach.max())
	one.free()
	_report("none of them glows, and each is drawn in four strokes at most", dull.is_empty(), str(dull))
	var strange := {}
	for pilot: String in HookRacks.StartPicks.LISTS:
		for stage in range(1, 7):
			for id: String in Parts.offer_pool(pilot, Parts.source_rarities("fabricator", stage)):
				if PartShapes.look_of(id) != id and PartShapes.look_of(id) != Parts.icon_of(id) or not ResourceLoader.exists(HookRacks.SYMBOLS % Parts.icon_of(id)):
					strange[id] = Parts.icon_of(id)
	_report("every other piece hangs as its kind, and its symbol says the same", strange.is_empty(), str(strange))
	var bare: Array = Relics.ROWS.keys().filter(func(id: String) -> bool: return RelicShapes.ids().count(id) != 1)
	_report("every dear piece has a shape of its own, and one only", bare.is_empty(), str(bare))
	# Danger alone is orange red. In the low sun a bright copper or apricot turns into it.
	var hot: Array = PartShapes.looks().filter(func(id: String) -> bool:
		var own: Color = PartShapes.colour(id)
		return (own.h < 0.115 or own.h > 0.94) and own.s > 0.45 and own.v > 0.5)
	_report("no piece wears danger's orange red", hot.is_empty(), str(hot))
	for id: String in RelicShapes.ids():
		_racks.clear()
		var rack = _racks.hang_dear(_game.ctx.terrain.drop_point(AT.x, AT.y, 0.0), Vector3(0.0, 0.0, 1.0), Relics.part_of(id), 1)
		var part := rack.hooks[0].part as MeshInstance3D
		var skins := part.mesh.get_surface_count() if part != null else 0
		var glows := 0
		var wide := 0.0
		var low := 0.0
		var high := 0.0
		for i in skins:
			glows += int((part.mesh.surface_get_material(i) as StandardMaterial3D).emission_enabled)
		for at: Vector3 in part.mesh.get_faces() if skins > 0 else PackedVector3Array():
			low = minf(low, at.y)
			high = maxf(high, at.y)
			wide = maxf(wide, Vector2(at.x, at.z).length())
		_report("%s hangs as itself, without a glow, clear of posts, tag and ground" % id, skins == 3 and glows == 0 and wide > 1.0 and wide < HookRacks.POST_ROOM - 0.3
			and high < HookRacks.ROPE + HookRacks.TAG_Y - HookRacks.TAG.y * 0.5 and HookRacks.BEAM_Y - HookRacks.ROPE + low > 0.0, "%d materials, %d glow, %.2f m to the side, %.2f to %.2f m" % [skins, glows, wide, low, high])


# On ground that falls away to one side every piece still hangs over its own ground, and the frame stays level.
func _judge_slope() -> void:
	var terrain = _game.ctx.terrain
	var way := Vector3(0.0, 0.0, 1.0)
	var found := Vector2.INF
	for i in 4000:
		var at := AT + Vector2(-90.0 + 3.0 * (i % 60), -90.0 + 3.0 * (i / 60))
		var left: float = terrain.height(at.x - HookRacks.HOOK_GAP, at.y) - terrain.height(at.x, at.y)
		var right: float = terrain.height(at.x + HookRacks.HOOK_GAP, at.y) - terrain.height(at.x, at.y)
		if left * right < 0.0 and absf(left) > 0.7 and absf(right) > 0.7 and absf(left) < 1.5 and absf(right) < 1.5:
			found = at
			break
	_report("there is a slope to hang a rack on", found != Vector2.INF, str(found))
	if found == Vector2.INF:
		return
	_racks.clear()
	var rack = _racks.hang_shop(terrain.drop_point(found.x, found.y, 0.0), way, 1)
	var over: Array = rack.hooks.map(func(hook) -> float: return hook.at().y - terrain.height(hook.at().x, hook.at().z))
	var want := HookRacks.BEAM_Y - HookRacks.ROPE
	_report("on a slope every piece hangs over its own ground", rack.hooks.size() == 3 and over.all(func(m: float) -> bool: return absf(m - want) < 0.05), "%s, wanted %.2f" % [over, want])
	var thick := 0.0
	for post: MeshInstance3D in rack.find_children("Post*", "MeshInstance3D", false, false):
		thick = maxf(thick, post.get_aabb().size.x)
	_report("a post is too thin to hide the ball", thick > 0.05 and thick < 0.2 * 2.0 * HookRacks.Tuning.RADIUS, "%.2f m thick" % thick)
	_racks.clear()


func _glows(mesh: Mesh) -> bool:
	return range(mesh.get_surface_count()).any(func(i: int) -> bool:
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		return mat != null and mat.emission_enabled)


# The outline a piece shows on its hook.
func _look(hung: Node3D) -> int:
	return hung.find_children("*", "MeshInstance3D", true, false)[0].mesh.get_instance_id()


# What the old list also did has to happen at a rack.
func _judge_trade() -> void:
	var run = _game.run
	var profile = _game.ctx.profile
	var at: Vector3 = _game.ctx.terrain.drop_point(AT.x, AT.y, 0.0)
	var far := at + Vector3(0.0, 1.05, HookRacks.CHANGE_M + 5.0)
	run.start_pick["taken"] = "cogs"
	run.cogs = 100000
	run.hp = run.max_hp
	_judge_pocket(at, far)
	_racks.clear()
	var rack = _racks.hang_shop(at, Vector3.BACK, 1)
	var last: HookRacks.Hook = rack.hooks[2]
	var cell: String = last.ware.id
	_racks.step(far, Vector3.ZERO, 0.0)
	_report("a whole ball finds a charge cell on the last hook", cell.begins_with("cell_") and last.open and last.holes.size() == HookRacks.HOLES, "%s, open %s" % [cell, last.open])
	run.hp = run.max_hp * 0.4
	_racks.step(at + Vector3(0.0, 1.05, HookRacks.CHANGE_M - 5.0), Vector3.ZERO, 0.0)
	var near: String = last.ware.word()
	_racks.step(far, Vector3.ZERO, 0.0)
	_report("a hurt ball finds the repair there, changed only from far off", near == "part" and last.ware.kind == HookRacks.Ware.Kind.REPAIR and last.open and last.holes.size() == HookRacks.HOLES,
		"near %s, far %s" % [near, last.ware.word()])
	profile.settle("ledger.found.1")
	var before: int = _game.progress.leaves_returned()
	Util.ram_hook(_game, last)
	var handed: int = _game.progress.leaves_returned()
	profile.settle("ledger.found.2")
	_game.events.boss_defeated.emit()
	_report("a buy hands in a carried leaf", before == 0 and handed == 1 and last.part == null, "%d, then %d" % [before, handed])
	var plain: Array = [rack.price(rack.hooks[0].ware)]
	profile.earn("ach_meta_spare_reroll", 1.0)
	_game.progress.reconcile_settled()
	_racks.clear()
	rack = _racks.hang_shop(at, Vector3.BACK, 1)
	plain.append(rack.price(rack.hooks[0].ware))
	for buys in [1, 2]:
		rack.purchases = buys
		plain.append(rack.price(rack.hooks[0].ware))
	_report("Spare Hook keeps the second buy at the first price", plain[1] == plain[2] and plain[3] == RingRows.part_price(1, HookRacks.Fabricators.tier_of(rack.hooks[0].ware.id), 1), str(plain))
	_racks.lay_out(OneSpot.new(at), 1)
	var off := at + Vector3(0.0, 1.05, HookRacks.BUILD_M * 1.5)
	_racks.step(off, Vector3.ZERO, 0.0)
	var short: int = _racks.racks.size()
	profile.earn("ach_meta_shelf_preview", 1.0)
	_game.progress.reconcile_settled()
	_racks.step(off, Vector3.ZERO, 0.0)
	_report("Long Look hangs the wares from further off", short == 0 and _racks.racks.size() == 1, "%d, then %d racks" % [short, _racks.racks.size()])
	run.extra["overrides"] = ["code_open_manifest"]
	_racks.lay_out(OneSpot.new(at), 1)
	_racks.step(at + Vector3(0.0, 40.0, 0.0), Vector3.ZERO, 0.0)
	_report("Open Manifest shuts the racks", _racks.racks.is_empty(), "%d racks" % _racks.racks.size())
	run.extra["overrides"] = ["code_single_docket"]
	var maker: String = _game.build.maker_target()
	var made: Array = []
	for hook in _racks.hang_shop(at, Vector3.BACK, 1).hooks.slice(0, 2):
		made.append(HookRacks.Parts.maker_of(hook.ware.id))
	_report("Single Docket hangs the pinned maker", maker != "" and made == [maker, maker], "%s of %s" % [made, maker])
	run.extra.erase("overrides")
	_report("no dear piece before the last boss", RingRows.dear_price(6) == 0 and RingRows.part_price(1, 1, 1) == 480, "stage 6 %d, second buy %d" % [RingRows.dear_price(6), RingRows.part_price(1, 1, 1)])


func _judge_pocket(at: Vector3, far: Vector3) -> void:
	var run: RunState = _game.run
	var stand: HookRacks = _racks
	var others := 0
	run.hp = run.max_hp
	for stage: int in [1, 3, 5]:
		others += int(stand.hang_shop(at, Vector3.BACK, stage).hooks[2].ware.kind == HookRacks.Ware.Kind.POCKET)
	var shop: HookRacks.Rack = stand.hang_shop(at, Vector3.BACK, 2)
	var last: HookRacks.Hook = shop.hooks[2]
	stand.step(far, Vector3.ZERO, 0.0)
	_report("a whole ball finds the second pocket in every other park", others == 0 and last.ware.kind == HookRacks.Ware.Kind.POCKET and last.open, "%d in between, then %s" % [others, last.ware.word()])
	run.hp = run.max_hp * 0.4
	stand.step(far, Vector3.ZERO, 0.0)
	var hurt: String = last.ware.word()
	run.hp = run.max_hp
	stand.step(far, Vector3.ZERO, 0.0)
	_report("a hurt ball finds the repair there first", hurt == "repair" and last.ware.kind == HookRacks.Ware.Kind.POCKET, "%s, then %s" % [hurt, last.ware.word()])
	stand.lay_out(OneSpot.new(at), 2)
	var _hung := stand.hang_shop(at, Vector3.BACK, 2)
	var left: Variant = JSON.parse_string(JSON.stringify(stand.as_it_stands()))
	stand.lay_out(OneSpot.new(at), 2)
	stand.stand_as_left(left)
	_report("the pocket still hangs when the run goes on", stand.racks.size() == 1 and stand.racks[0].hooks[2].ware.kind == HookRacks.Ware.Kind.POCKET, "%d racks" % stand.racks.size())
	stand.lay_out(null, 1)
	shop = stand.hang_shop(at, Vector3.BACK, 2)
	last = shop.hooks[2]
	stand.step(far, Vector3.ZERO, 0.0)
	var price: int = shop.price(last.ware)
	var purse: int = run.cogs
	var slots: int = run.consumable_capacity()
	Util.ram_hook(_game, last)
	_report("a buy gives the second pocket for its price", slots == 1 and run.consumable_capacity() == 2 and purse - run.cogs == price and price > 0, "%d to %d pockets for %d of %d" % [slots, run.consumable_capacity(), purse - run.cogs, price])
	stand.step(far, Vector3.ZERO, 0.0)
	var again: HookRacks.Rack = stand.hang_shop(at, Vector3.BACK, 4)
	_report("no rack sells it a second time", again.hooks[2].ware.kind != HookRacks.Ware.Kind.POCKET and not last.open, again.hooks[2].ware.word())
	stand.lay_out(null, 1)
	run.consumable_slots = 1


func _judge() -> void:
	var c: Dictionary = _cases[_idx]
	var kind := String(c["kind"])
	var hz := int(c["hz"])
	var after := _planar()
	if kind == "first":
		print("     %dHz first roll, not counted: %.2f -> %.2f m/s" % [hz, _before, after])
		return
	if kind == "bare":
		_bare[hz] = after
		_bare_way[hz] = _way()
		_report("%dHz bare" % hz, _before >= SPEED, "%.2f -> %.2f m/s without a rack" % [_before, after])
		return
	var run = _game.run
	var turned := absf(rad_to_deg((_bare_way[hz] as Vector2).angle_to(_way())))
	var ok: bool = _before >= SPEED and turned <= TURN_SLACK_DEG
	ok = ok and (after >= _before if kind in HITS else absf(after - float(_bare[hz])) <= PAST_SLACK)
	var got: bool = run.parts != _parts
	match kind:
		"through":
			ok = ok and run.cogs == _cogs and not got and _rack.purchases == 0 and HookRacks.HELD in _heard and not HookRacks.TAKEN in _heard and _hook.open
		"buy", "early", "dear":
			ok = ok and run.cogs == _cogs - _price and run.parts.size() == _parts.size() + 1 and HookRacks.TAKEN in _heard
			if kind != "dear":
				var again: int = _rack.price(_hook.ware)
				var tier := HookRacks.Fabricators.tier_of(_hook.ware.id)
				ok = ok and _price == RingRows.part_price(1, tier) and again == RingRows.part_price(1, tier, 1)
		"poor":
			ok = ok and run.cogs == _cogs and not got and HookRacks.HELD in _heard and not HookRacks.TAKEN in _heard
		"repair":
			ok = ok and run.cogs == _cogs - _price and absf(run.hp - minf(run.max_hp, _hp + run.max_hp * RingRows.REPAIR_SHARE)) < 0.5
		"swap":
			ok = ok and run.cogs == _cogs - _price and _swap in run.parts and not OLD in run.parts and _hook.part != null
		"beside":
			ok = ok and run.cogs == _cogs - _price and _other in run.parts and OLD in run.parts and _hook.part == null
		"gift":
			ok = ok and run.cogs == _cogs and "hot_rivets" in run.parts and _rack.hooks.all(func(hook) -> bool: return not hook.open)
		"gift through":
			ok = ok and run.cogs == _cogs and not got and run.start_pick_pending() and _racks.gift_waits() and _rack.hooks.all(func(hook) -> bool: return hook.open)
		"past":
			ok = ok and run.cogs == _cogs and not got and not _heard.any(func(kind: String) -> bool: return kind in [HookRacks.TAKEN, HookRacks.HELD, HookRacks.SALE])
	_report("%dHz %s" % [hz, kind], ok, "%.2f -> %.2f m/s (bare %.2f), turned %.2f deg | cogs %d -> %d, price %d | parts %d -> %d | %s" % [
		_before, after, _bare[hz], turned, _cogs, run.cogs, _price, _parts.size(), run.parts.size(), str(_heard)])


func _along() -> float:
	return _game.player.shown_position().z - AT.y


func _way() -> Vector2:
	var v: Vector3 = _game.player.state.velocity
	return Vector2(v.x, v.z)


func _planar() -> float:
	return _way().length()


func _report(label: String, ok: bool, line: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, line, "PASS" if ok else "FAIL"])


func _finish() -> bool:
	Engine.physics_ticks_per_second = 90
	print("hook_rack_test: ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(1 if _failures else 0)
	return true
