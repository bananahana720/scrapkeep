extends SceneTree
# guards: src/combat/blow_out.gd _blow wind
# smoke: solo fixed-fps=60 timeout=120s

# Tarn as a rogue (the dial tarn.rogue): the usual Tarn is untouched with the dial at 0; no press of the new kit
# takes speed from a rolling ball; a whole blow that hits gives the claw line back; going out winds the next one;
# and the dial says which button has the claw line and which the hook.

@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const BlowOut := preload("res://src/combat/blow_out.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
# Open and nearly level ground in the park.
const FIELD := Vector2(200.0, 80.0)
const SPEED := 20.0
# Room for solver noise against a run on the same ground with no press and no machine.
const SLIP := 0.3
const WATCH_S := 0.9

var _t := T.new("tarn_rogue_kit_test")
var _game
var _player
var _blow_out
var _source := Intent.Scripted.new()
var _spot := Vector3.ZERO
var _blows: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _boot()
	await _usual()
	await _speed()
	await _claw_back()
	await _wind()
	await _buttons()
	_shown()
	ChallengeDials.reset()
	_t.check("the dial is back at 0", not ClassDef.tarn_is_rogue())
	quit(_t.verdict())


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_stop: float) -> void: pass
	_blow_out = _game.combat.blow_out
	_blow_out.blew.connect(func(_where: Vector3, _radius: float, wind: float, hits: int) -> void: _blows.append([wind, hits]))
	await _ticks(5)
	_spot = _ground(Vector3.ZERO)
	# Level from side to side, and no steeper than a gentle slope along the way the ball rolls.
	var worst := 0.0
	for z in range(-24, 41, 8):
		var middle: float = _game.ctx.terrain.height(FIELD.x, FIELD.y + z)
		worst = maxf(worst, absf(_game.ctx.terrain.height(FIELD.x, FIELD.y + z + 8) - middle) - 0.5)
		for x in [-16, 16]:
			worst = maxf(worst, absf(_game.ctx.terrain.height(FIELD.x + x, FIELD.y + z) - middle) - 0.2)
	_t.check("the field is near level", worst <= 0.0, "%.2f m over the limit" % worst)

func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _seconds(s: float) -> void:
	await _ticks(ceili(s * Engine.physics_ticks_per_second))


# Where the ball rests, this far across the ground from the middle of the field.
func _ground(off: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(FIELD.x + off.x, FIELD.y + off.z, Tuning.RADIUS + 0.02)


func _dial(value: float) -> void:
	ChallengeDials.set_overrides({"tarn.rogue": value}, true)
	var def: Resource = ClassDef.by_id("tarn")
	_game.run.class_def = def
	_player.fit_class(def)


# Ball at rest or rolling from the middle, no machines, claw ready, blow whole.
func _fresh(velocity := Vector3.ZERO) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_source.hold = {}
	_source.press = {}
	_player.reset_to(_spot, velocity)
	_player.abilities.refill()
	_blow_out.reset()
	_blows.clear()
	_game.camera.snap(Vector3.BACK)
	_game.camera.pitch = 0.0


# Machines that stand still, at places across the ground from the middle.
func _machines(places: Array) -> void:
	for place: Vector3 in places:
		var at := _ground(place)
		var enemy: Node3D = _game.combat.spawn_enemy("chaser", Vector3(at.x, _game.ctx.terrain.height(at.x, at.z) + 1.5, at.z))
		enemy.hp = 100000.0
		enemy.max_hp = 100000.0
		enemy.process_mode = Node.PROCESS_MODE_DISABLED


# --- 1. the dial at 0 ---

func _usual() -> void:
	var def: Resource = ClassDef.by_id("tarn")
	_t.eq("dial 0: Tarn's kit", [def.weapon_id, def.movement_id, def.special_id, def.throws, def.base_hp, def.claw_on_hook],
		["claw_sweep", "claw_pull", "clamp", "fetches", 135.0, false])
	_game.run.class_def = def
	_player.fit_class(def)
	_fresh()
	_machines([Vector3(0.0, 0.0, 3.0)])
	for i in 3:
		_source.press = {"fire_pressed": true}
		_source.hold = {"fire_held": true}
		await _seconds(0.4)
	_t.check("dial 0: a fire press never blows out", _blows.is_empty() and not _blow_out.fitted(), "%d blows" % _blows.size())


# --- 2. no press takes speed ---

# One rolling run. The press, if any, comes after a short roll. Gives the planar speed of the step before it and of every step after.
func _roll(places: Array, press: String) -> Dictionary:
	_fresh(Vector3.BACK * SPEED)
	_machines(places)
	await _seconds(0.15)
	var out := {"before": _player.planar_velocity().length(), "after": PackedFloat32Array(), "marked": is_instance_valid(_player.kit.leap_aim), "near": INF}
	if press != "":
		_source.press = {press: true}
	var machine: Node3D = get_nodes_in_group("enemy")[0] if not places.is_empty() else null
	for i in ceili(WATCH_S * Engine.physics_ticks_per_second):
		await physics_frame
		out.after.append(_player.planar_velocity().length())
		if machine != null:
			out.near = minf(out.near, (machine.global_position - _player.ball_position()).slide(Vector3.UP).length())
	out.spent = not _player.abilities.ready(AbilityState.MOVEMENT)
	return out


# The step where the run falls farthest short of the ground alone.
func _keeps(label: String, got: Dictionary, alone: Dictionary) -> void:
	var worst := 0
	for i in got.after.size():
		if got.after[i] - alone.after[i] < got.after[worst] - alone.after[worst]:
			worst = i
	_t.check(label + " takes no speed", got.after[worst] >= alone.after[worst] - SLIP,
		"%.1f before; worst step %d: %.1f, without the press and machines %.1f" % [got.before, worst, got.after[worst], alone.after[worst]])


func _speed() -> void:
	_dial(1.0)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _ticks(2)
		var alone := await _roll([], "")
		_t.near("%d Hz: the ball rolls at about 20 m/s" % hz, alone.before, SPEED, 2.0)
		# Beside the way, so the ball touches none of them.
		var blow := await _roll([Vector3(6.0, 0.0, 6.0), Vector3(-6.0, 0.0, 8.0), Vector3(7.0, 0.0, 11.0)], "fire_pressed")
		_t.check("%d Hz: the whole blow hits" % hz, _blows.size() == 1 and _blows[0][0] >= BlowOut.WHOLE and _blows[0][1] > 0, str(_blows))
		_keeps("%d Hz: a whole blow that hits" % hz, blow, alone)
		# With dial 1 the claw line is on the hook's button.
		var into := await _roll([Vector3(0.0, 0.0, 20.0)], "harpoon_pressed")
		_t.check("%d Hz: the claw line goes onto the machine" % hz, into.marked and into.spent and into.near < 3.0,
			"marked %s, spent %s, nearest %.1f m" % [into.marked, into.spent, into.near])
		_keeps("%d Hz: the claw line in" % hz, into, alone)
		var out := await _roll([], "harpoon_pressed")
		_t.check("%d Hz: the claw line out is spent" % hz, out.spent and not out.marked)
		_keeps("%d Hz: the claw line out" % hz, out, alone)
	Engine.physics_ticks_per_second = 60


# --- 3. the claw line back ---

# One fire press at rest, with the claw line spent before it.
func _blow_spent() -> Array:
	_player.abilities.spend(AbilityState.MOVEMENT)
	_blows.clear()
	_source.press = {"fire_pressed": true}
	await _ticks(3)
	return _blows[0] if _blows.size() == 1 else [-1.0, -1]


func _claw_back() -> void:
	_dial(1.0)
	_fresh()
	await _ticks(5)
	var got := await _blow_spent()
	_t.check("a whole blow at nobody keeps the claw line spent", got[0] >= BlowOut.WHOLE and got[1] == 0
			and not _player.abilities.ready(AbilityState.MOVEMENT), "wind and hits %s" % [got])
	_fresh()
	var about := [Vector3(0.0, 0.0, 3.0), Vector3(3.0, 0.0, 0.0)]
	_machines(about)
	await _ticks(5)
	got = await _blow_spent()
	_t.check("a whole blow that hits gives the claw line back", got[0] == 1.0 and got[1] > 0
			and _player.abilities.ready(AbilityState.MOVEMENT), "wind and hits %s" % [got])
	await _seconds(0.5)
	# The first blow hurled them off: stand new ones in reach of a weak one.
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_machines(about)
	_player.reset_to(_spot)
	await _ticks(3)
	got = await _blow_spent()
	_t.check("a second blow from the same place is weak and gives nothing back", got[0] >= 0.0 and got[0] < 0.05 and got[1] > 0
			and not _player.abilities.ready(AbilityState.MOVEMENT), "wind and hits %s" % [got])


# --- 4. winding up ---

func _at(off: float) -> float:
	_player.reset_to(_ground(Vector3(off, 0.0, 0.0)))
	await _ticks(3)
	return _blow_out.wind()


func _wind() -> void:
	_dial(1.0)
	_fresh()
	await _ticks(3)
	_source.press = {"fire_pressed": true}
	await _ticks(3)
	var start: float = _blow_out.wind()
	var half: float = await _at(BlowOut.WIND_M * 0.5)
	var back: float = await _at(0.0)
	var other: float = await _at(-BlowOut.WIND_M * 0.5)
	var whole: float = await _at(BlowOut.WIND_M)
	var home: float = await _at(0.0)
	_t.check("wind starts at nothing", start < 0.05, "%.2f" % start)
	_t.near("half way out winds half", half, 0.5, 0.05)
	_t.near("coming back adds nothing", back, half, 0.01)
	_t.near("as far the other way adds nothing", other, half, 0.02)
	_t.near("WIND_M away it is whole", whole, 1.0, 0.01)
	_t.near("and it stays whole", home, 1.0, 0.01)


# --- 5. the two buttons ---

func _press_one(button: String) -> Dictionary:
	_fresh()
	_machines([Vector3(0.0, 0.0, 14.0)])
	await _seconds(0.2)
	_source.press = {button: true}
	var hooked := false
	for i in 30:
		await physics_frame
		hooked = hooked or _player.kit.hooked
	return {"claw": not _player.abilities.ready(AbilityState.MOVEMENT), "hook": hooked}


func _buttons() -> void:
	for dial: float in [1.0, 2.0]:
		_dial(dial)
		var claw := "harpoon_pressed" if dial == 1.0 else "shift_pressed"
		var hook := "shift_pressed" if dial == 1.0 else "harpoon_pressed"
		var got := await _press_one(claw)
		_t.check("dial %d: %s uses the claw line" % [dial, claw], got.claw and not got.hook, str(got))
		got = await _press_one(hook)
		_t.check("dial %d: %s fires the shared hook" % [dial, hook], got.hook and not got.claw, str(got))


# The row of tools on screen has no gap for the clamp, and no card speaks of it.
func _shown() -> void:
	_dial(1.0)
	var shown: Array = AbilitySlots.new().slots(_game).map(func(entry: Dictionary) -> String: return String(entry.get("slot", "")))
	_t.check("the tools are on screen without a special", AbilityState.WEAPON in shown and AbilityState.MOVEMENT in shown and not AbilityState.SPECIAL in shown, str(shown))
	for first: bool in [false, true]:
		var clamps: Array = UpgradeTree.nodes("tarn", first).filter(func(n: Dictionary) -> bool: return n["key"] == "special" or "lamp" in String(n["effect"]))
		_t.check("no card for the clamp", clamps.is_empty(), str(clamps))
