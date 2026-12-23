extends SceneTree

# No comic words in a run: a splash, a burst, a companion's assist or a hit on armour says
# itself with shape, motion and sound. Every world effect, every assist and both armour reads
# are played in a real run, and none may put drawn text over the world. A word the test draws
# itself proves the search finds one.

const Game := preload("res://src/game.gd")
const Companion := preload("res://src/core/companion.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const Word := preload("res://src/presentation/world_fx/world_fx_word.gd")
const T := preload("res://tests/support/t.gd")

const RAM := 20.0
const PUNCH := 30.0

var _t := T.new("no_comic_words_test")
var _game
var _ticks := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_ticks += 1
	if _ticks == 1:
		_game.ctx.calm = true
		_game.flow.press_start()
		_game.flow.choose_class(0)
		_game.run.set_max_hp(99999.0)
		return false
	if _ticks < 12:
		return false
	_check_effects()
	_check_armour()
	_check_assists()
	quit(_t.verdict())
	return true


# Every word there is in the world, one entry per label and wording. Hidden ones count: a card
# up or a layer switched off only holds a word back until the screen is clear.
func _text() -> Dictionary:
	var out := {}
	for label: Label3D in root.find_children("*", "Label3D", true, false):
		if label.text != "":
			out["%d %s" % [label.get_instance_id(), label.text]] = label.text
	return out


func _drawn_by(moment: Callable) -> Array:
	var before := _text()
	moment.call()
	var after := _text()
	return after.keys().filter(func(k): return not before.has(k)).map(func(k): return after[k])


func _spot(offset := Vector3.ZERO) -> Vector3:
	return _game.player.shown_position() + offset


func _check_effects() -> void:
	var fx := WorldFx.current
	_t.check("guard: the run has its effects, at full motion", fx != null and not fx.reduced_motion)
	if fx == null:
		return
	_t.eq("guard: the search sees a word over the world",
		_drawn_by(func(): Word.stamp(fx, "CONTROL", _spot())), ["CONTROL"])
	var words := []
	for hook in Specs.HOOKS:
		for word in _drawn_by(func(): fx.play(hook, _spot(Vector3(0, 0, -3)))):
			words.append("%s: %s" % [hook, word])
	_t.check("guard: there are effects to play", Specs.HOOKS.size() >= 10, str(Specs.HOOKS.size()))
	_t.eq("no effect draws a word", words, [])


# A plated machine ahead of the ball takes a blow its armour resists and one it gives way to.
func _check_armour() -> void:
	_t.check("guard: the run is in play, so a read is recorded", _game.flow.in_play())
	var terrain = _game.ctx.terrain
	var ahead: Vector3 = terrain.spawn_point(1) + terrain.entry_heading(1) * 14.0
	var side: Vector3 = Vector3.UP.cross(terrain.entry_heading(1)).normalized() * 6.0
	for blow: Array in [["test_bolt", "weapon", "resisted", -1.0], ["electrify", "", "weak", 1.0]]:
		var at: Vector3 = ahead + side * float(blow[3])
		var crew: Node3D = _game.ctx.spawner.spawn_enemy("drill_crew", terrain.drop_point(at.x, at.z, 1.5))
		crew.set_process(false)
		crew.set_physics_process(false)
		crew.plates = 0
		var said := _drawn_by(func(): _game.combat.strike(crew, blow[0], PUNCH, "", blow[1]))
		_t.eq("guard: the armour read the blow as %s" % blow[2], String(crew.get_meta("armour_read", "")), blow[2])
		_t.eq("a %s blow draws no word" % blow[2], said, [])
		_t.check("guard: the badge says it instead", crew.has_node("ArmourIcon"))


func _check_assists() -> void:
	var combat = _game.ctx.spawner
	var body = _game.presentation.get_node_or_null("CompanionBody")
	_t.check("guard: the companion has a body", body != null)
	if body == null:
		return
	var pal := Companion.new()
	pal.acquire("ram_prow")
	pal.assemble(["ram_prow"])
	_game.ctx.run.companion = pal.to_dict()
	body._process(0.0)
	var shown: int = body.assists_shown

	# One assist the way a run calls it: a full gauge and a ram.
	var near := _spot(Vector3(0, 0, -4))
	var foe: Node3D = combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(near.x, near.z, 2.4))
	foe.hp = 99999.0
	foe.max_hp = 99999.0
	combat.assist_charge = Companion.ASSIST_FULL
	_t.eq("a ram with a full gauge draws no word", _drawn_by(func(): combat.strike(foe, "ram", RAM)), [])
	_t.eq("guard: that ram called the assist", body.assists_shown, shown + 1)

	var words := []
	for family in Companion.ASSISTS:
		var row: Dictionary = Companion.ASSISTS[family].duplicate()
		row.merge({"cue": "assist_" + String(row["id"]), "at": near, "radius": Companion.ASSIST_RADIUS,
			"knock": 1.0, "area": 1.0, "layers": 2, "hits": 1, "mark": 1})
		for word in _drawn_by(func(): combat.companion_assisted.emit(row)):
			words.append("%s: %s" % [row["id"], word])
	_t.eq("guard: the body heard every assist", body.assists_shown, shown + 1 + Companion.ASSISTS.size())
	_t.eq("no assist draws a word", words, [])
