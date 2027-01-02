extends SceneTree

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration", "unsafe_cast")

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const TreePick := preload("res://src/ui/tree_pick.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const JobCard := preload("res://src/ui/job_card.gd")
const Makers := preload("res://src/ui/makers.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const T := preload("res://tests/support/t.gd")

# A side of a craft turn lists in "dead" the upgrades it makes useless.
# - its card, opened in the real picker, shows each of those the pilot holds, with its name and picture, struck
#   out, says it aloud, and shows no other;
# - the names fit their small posters;
# - no card shows an upgrade in "dead_once", and those a pilot holds when the turn comes work with it in the running game;
# - a saved run keeps a pick that an earlier build offered in place of one of those.
# PLANT --plant-no-path -> [turn_s_pass shows the held s_arc_nest]: the picker is told the pilot holds nothing

const SABLE := "pylon_engineer"
const RIVET := "runner_gunner"
const CANNON := "remembered_cannon"
const START := Vector3(0.0, 401.5, 0.0)
const SAYS := "Ends "

var _t := T.new("turn_shows_what_it_ends_test")
var _game
var _player
var _combat
var _source := Intent.Scripted.new()
var _released := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _cards()
	_saved_runs()
	await _stand_up()
	await _cannon()
	await _sable()
	await _rivet()
	_game.free()
	quit(_t.verdict())


# The card of one side as the workshop opens it.
func _open(picker: TreePick, class_id: String, number: int, side: int, held: Array) -> Array:
	var color: Color = ClassDef.by_id(class_id).color
	picker.open(class_id, -number, CraftTurns.pair(class_id, number), [] if T.plant_active("--plant-no-path") else held, color)
	var card = picker.cards()[side]
	var drawn: PackedStringArray = card.drawn_words()
	# What is drawn beyond the title and the rows of the card itself.
	var plain := 1
	for strip: Array in KitArt.comparisons(card.node, KitArt.for_node(card.node_id())):
		plain += strip.size()
	return [drawn.slice(drawn.size() - maxi(0, drawn.size() - Keycap.words(KitArt.pick_key("key_%d" % (side + 1), false)).size() - plain)), String(card.accessibility_description)]


func _name(class_id: String, id: String) -> String:
	return String(UpgradeTree.node(class_id, id).get("name", ""))


# Every set of picks a pilot can hold when a turn is offered.
func _paths(class_id: String, most: int, picks: Array = []) -> Array:
	var tree := UpgradeTree.new()
	tree.reset(class_id)
	tree.allowed = most
	for id: String in picks:
		var _took := tree.pick(id)
	var next := tree.offered(class_id, picks.size() + 1) if picks.size() < most else []
	if next.is_empty():
		return [picks]
	var out := []
	for n: Dictionary in next:
		out.append_array(_paths(class_id, most, picks + [n["id"]]))
	return out


func _cards() -> void:
	var picker := TreePick.new()
	root.add_child(picker)
	await process_frame
	var font: Font = UiFonts.bold()
	var room := JobCard.ENDED.x - 12.0
	var named := 0
	var kept := 0
	for class_id: String in CraftTurns.ROWS:
		var number := 0
		for row: Dictionary in CraftTurns.rows(class_id):
			number += 1
			var paths := _paths(class_id, UpgradeTree.depth_cap(int(row["after_world"])))
			for side in 2:
				var turn: Dictionary = row["pair"][side]
				var id := String(turn["id"])
				var dead: Array = turn.get("dead", [])
				var none := _open(picker, class_id, number, side, [])
				_t.check("%s with nothing held ends nothing" % id, none[0].is_empty() and not String(none[1]).contains(SAYS), str(none))
				var once: Array = turn.get("dead_once", [])
				kept += once.size()
				var still := _open(picker, class_id, number, side, once)
				_t.check("%s does not name what still works" % id, still[0].is_empty() and not String(still[1]).contains(SAYS), str(still))
				for gone: String in dead:
					named += 1
					var got := _open(picker, class_id, number, side, [gone])
					var want := _name(class_id, gone)
					_t.check("%s shows the held %s" % [id, gone],
						want != "" and Array(got[0]) == [want] and String(got[1]).split("\n").has(SAYS + want), str(got))
					_t.check("%s has a picture to strike out" % gone, KitArt.for_node(gone).get("picture") is Texture2D)
					var px := Makers.fit(font, want, room, JobCard.ENDED_WORDS, 1)
					_t.check("%s fits its small poster" % want, px >= 18, "%d px" % px)
				var seen := {}
				for path: Array in paths:
					var held := path.filter(func(p): return p in dead)
					if held.is_empty() or seen.has(str(held)):
						continue
					seen[str(held)] = true
					var got := _open(picker, class_id, number, side, path)
					var shown := Array(got[0])
					var all := held.all(func(p): return _name(class_id, p) in shown and String(got[1]).contains(_name(class_id, p)))
					var others := dead.any(func(p): return not p in held and _name(class_id, p) in shown)
					_t.check("%s shows %s of a real run and no other" % [id, ", ".join(PackedStringArray(held))], all and not others, str(got))
	_t.check("some side has something to name", named > 0, "%d" % named)
	_t.check("some side leaves an upgrade working", kept > 0, "%d" % kept)
	picker.free()


# The pair an earlier build offered: the nearest upgrade of the same depth stood in for a dead one.
func _earlier(class_id: String, pair: Array, gone: Array, picks: Array) -> Array:
	var list := UpgradeTree.nodes(class_id)
	var at := pair.map(func(id): return UpgradeTree.index_of(class_id, id))
	for side in 2:
		if not pair[side] in gone:
			continue
		var best := -1
		for i in list.size():
			var id: String = list[i]["id"]
			if UpgradeTree.depth_of(i) != UpgradeTree.depth_of(at[side]) or i in at or id in gone or id in picks:
				continue
			if best < 0 or absi(i - int(at[side])) < absi(best - int(at[side])):
				best = i
		if best >= 0:
			at[side] = best
	return at.map(func(i): return list[i]["id"])


func _saved(class_id: String, turns: Array, picks: Array, replaying: bool) -> UpgradeTree:
	var tree := UpgradeTree.new()
	tree.reset(class_id)
	tree.restore_turns(turns)
	tree.allowed = UpgradeTree.DEPTHS
	tree.replaying = replaying
	for id: String in picks:
		var _took := tree.pick(id)
	return tree


func _saved_runs() -> void:
	var tried := 0
	for class_id: String in CraftTurns.ROWS:
		var before: Array = [[]]
		for row: Dictionary in CraftTurns.rows(class_id):
			var with: Array = []
			for turns: Array in before:
				for turn: Dictionary in row["pair"]:
					var held: Array = turns + [turn["id"]]
					with.append(held)
					var once: Array = turn.get("dead_once", [])
					var gone: Array = []
					for taken: String in held:
						var side := CraftTurns.node(class_id, taken)
						gone.append_array(side.get("dead", []) + side.get("dead_once", []))
					for id: String in once:
						var path := UpgradeTree.path_to(class_id, id)
						var parents := path.slice(0, path.size() - 1)
						var tree := _saved(class_id, held, parents, false)
						# An earlier turn can take the road to it away.
						if tree.picks.size() != parents.size():
							continue
						var pair := tree.offered(class_id, path.size()).map(func(n): return n["id"])
						_t.check("%s is offered after %s" % [id, "+".join(PackedStringArray(held))], id in pair, str(pair))
						for old: String in _earlier(class_id, pair, gone, parents):
							if old in pair:
								continue
							tried += 1
							var named := "%s in place of %s after %s" % [old, id, "+".join(PackedStringArray(held))]
							_t.check("a new run refuses %s" % named, not _saved(class_id, held, parents, false).pick(old))
							_t.check("a saved run keeps %s" % named, _saved(class_id, held, parents, true).pick(old))
			before = with
	_t.check("a saved run had an older pick to keep", tried > 0, "%d" % tried)


func _stand_up() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	_game.events.gauge_released.connect(func(_id: String, _fraction: float): _released += 1)


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# Picks the way to each upgrade first and takes the turns after, as a run does.
func _fit(class_id: String, wanted: Array, turns: Array) -> void:
	var def: Resource = ClassDef.by_id(class_id)
	_game.run.class_def = def
	_player.tree.reset(class_id)
	_player.fit_class(def)
	_player.tree.allowed = UpgradeTree.DEPTHS
	# The wide trees of the later worlds hold these upgrades.
	_player.tree.world_one = false
	for id: String in wanted:
		for step in UpgradeTree.path_to(class_id, id):
			if not step in _player.tree.picks:
				var _took: bool = _player.tree.pick(step)
		_t.check("the pilot holds %s" % id, id in _player.tree.picks, str(_player.tree.picks))
	_player.tree.allowed = _player.tree.picks.size()
	_player.tree.restore_turns(turns)
	_source.hold = {}
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await _wait(0.5)
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	_player.chain.reset()
	_player.abilities.refill()


# How many metres of load the gun gets from each metre rolled, after one shot has emptied it.
func _load_per_metre(killing: bool) -> float:
	var before: int = _combat.volleys
	_source.press = {"fire_pressed": true, "fire_held": true}
	for i in 90:
		await physics_frame
		if _combat.volleys > before:
			break
	_player.reset_to(START)
	await _wait(0.2)
	if killing:
		var enemy: Node3D = _combat.spawn_enemy("chaser", START + Vector3(0.0, -0.5, 40.0))
		enemy.live = func() -> bool: return false
		enemy.hp = 1.0
		_combat.apply_kit_hit(enemy, "arc", 1000.0, Vector3.UP, {"knock": 0.0})
	var from: float = _combat.lane_load()
	var metres := 0.0
	for i in 30:
		_player.set_velocity_now(Vector3.FORWARD * 20.0)
		_player.state.velocity = Vector3.FORWARD * 20.0
		await physics_frame
		metres += _player.planar_velocity().length() / Engine.physics_ticks_per_second
	return (_combat.lane_load() - from) * Weapons.LOAD_METRES / metres


func _cannon() -> void:
	var turn := ["turn_c_load"]
	await _fit(CANNON, [], turn)
	var plain := await _load_per_metre(false)
	_t.check("rolling loads the gun", plain > 0.5, "%.2f" % plain)
	await _fit(CANNON, ["c_quick_lane"], turn)
	var quick := await _load_per_metre(false)
	_t.near("c_quick_lane loads it a quarter faster", quick / plain, 1.25, 0.06)
	await _fit(CANNON, ["c_lane_fever"], turn)
	var calm := await _load_per_metre(false)
	var fever := await _load_per_metre(true)
	_t.near("c_lane_fever loads it faster after a kill", fever / calm, Weapons.OVERDRIVE_RATE, 0.12)


func _sable() -> void:
	for first: String in ["turn_s_standing", "turn_s_pass"]:
		await _fit(SABLE, ["s_echo_gauge"], [first, "turn_s_drum"])
		var slot = _player.abilities.slot(AbilityState.SPECIAL)
		var held: int = slot.charges
		_released = 0
		for shot in 2:
			_source.hold = {"special_held": true}
			_source.press = {"special_pressed": true}
			await _wait(0.3)
			_source.hold = {}
			await _wait(0.4)
		_t.eq("s_echo_gauge holds two discharges and both fire after %s" % first, [held, _released], [2, 2])


# How many steps one sprint lasts.
func _sprint(fire: bool) -> int:
	_source.hold = {}
	_player.reset_to(START)
	await _wait(0.5)
	_player.abilities.refill()
	_source.hold = {"movement_held": true, "fire_held": fire, "move": Vector2(0.0, 1.0)}
	_source.press = {"movement_pressed": true}
	var steps := 0
	var waited := 0
	while waited < 480 and (steps == 0 or _player.kit.sprinting):
		await physics_frame
		waited += 1
		steps += int(_player.kit.sprinting)
	return steps


func _rivet() -> void:
	await _fit(RIVET, ["r_run_gun"], [])
	var quiet := await _sprint(false)
	var firing := await _sprint(true)
	_t.check("without the turn r_run_gun makes a firing sprint longer", quiet > 0 and firing > quiet * 1.5, "%d and %d steps" % [quiet, firing])
	await _fit(RIVET, ["r_run_gun"], ["turn_r_through"])
	quiet = await _sprint(false)
	firing = await _sprint(true)
	_t.check("with turn_r_through holding fire does not make it longer", quiet > 0 and absi(firing - quiet) <= 1, "%d and %d steps" % [quiet, firing])
