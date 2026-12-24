extends SceneTree

const Game := preload("res://src/game.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

# The light that stays on whoever's blow cost the ball something (combat/enemy.gd hold_strike_light):
# never more than a trace of red, always fading, out after its time, gone at once on a machine that opens,
# and none of it changes the two frames in which a strike begins. A small machine, a machine with a part of
# its own that lights up, and a big one that opens, each at 60, 90 and 120 Hz.

const SECONDS := 0.6
const KINDS := ["chaser", "mag_trapper", "rogue_crane"]

var _t := T.new("held_strike_light_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	_game.ctx.calm = true
	for kind in KINDS:
		for hz in [60, 90, 120]:
			_fades(kind, hz)
	_goes_when_it_opens()
	_stays_off_an_open_one()
	_game.free()
	quit(_t.verdict())


func _machine(kind: String) -> Node3D:
	var body = _game.ctx.spawner.spawn_enemy(kind, Vector3(0.0, 40.0, 0.0))
	body.set_physics_process(false)
	return body


# The most red found on any part that is painted by a material of its own.
func _reddest(body: Node3D, rest: Dictionary) -> float:
	var most := 0.0
	for part in body.find_children("*", "MeshInstance3D", true, false):
		var mat := part.material_override as StandardMaterial3D
		if mat == null or not rest.has(part):
			continue
		var from: Color = rest[part]
		var way := Vector3(Palette.HAZARD.r - from.r, Palette.HAZARD.g - from.g, Palette.HAZARD.b - from.b)
		var gone := Vector3(mat.albedo_color.r - from.r, mat.albedo_color.g - from.g, mat.albedo_color.b - from.b)
		if way.length() > 0.05:
			most = maxf(most, gone.length() / way.length())
	return most


func _colours(body: Node3D) -> Dictionary:
	var out := {}
	for part in body.find_children("*", "MeshInstance3D", true, false):
		var mat := part.material_override as StandardMaterial3D
		if mat != null and not String(part.name).contains("Core"):
			out[part] = mat.albedo_color
	return out


func _fades(kind: String, hz: int) -> void:
	var body := _machine(kind)
	var rest := _colours(body)
	body.hold_strike_light(SECONDS)
	var last: float = body.strike_tint()
	var most := maxf(last, _reddest(body, rest))
	var falls := last > 0.0
	var seconds := 0.0
	while body.strike_flashing() and seconds < SECONDS * 2.0:
		body.show_light(1.0 / hz)
		seconds += 1.0 / hz
		most = maxf(most, maxf(body.strike_tint(), _reddest(body, rest)))
		falls = falls and body.strike_tint() < last
		last = body.strike_tint()
	_t.check("%s at %d Hz: never more than a quarter red" % [kind, hz], most > 0.2 and most <= Enemy.HELD_TINT + 0.001, "%.3f at the most" % most)
	_t.check("%s at %d Hz: it only fades" % [kind, hz], falls)
	_t.check("%s at %d Hz: it is out after its time, in its own colours" % [kind, hz], absf(seconds - SECONDS) <= 1.5 / hz and _reddest(body, rest) < 0.001, "%.3f s" % seconds)
	body.free()


func _goes_when_it_opens() -> void:
	var crane := _machine("rogue_crane")
	crane.begin_act(crane.Act.AIM)
	var rest := _colours(crane)
	crane.hold_strike_light(SECONDS)
	crane.show_light(1.0 / 90.0)
	_t.check("the crane is lit while it is shut", crane.strike_tint() > 0.2)
	crane.begin_act(crane.Act.OPEN)
	crane.show_light(1.0 / 90.0)
	_t.check("it opens, and the light is gone in the same tick", crane.is_weak() and crane.strike_tint() == 0.0 and _reddest(crane, rest) < 0.001)
	crane.free()


func _stays_off_an_open_one() -> void:
	var crane := _machine("rogue_crane")
	crane.begin_act(crane.Act.OPEN)
	var rest := _colours(crane)
	crane.hold_strike_light(SECONDS)
	_t.check("a crane that lies open already takes no light", crane.strike_tint() == 0.0 and _reddest(crane, rest) < 0.001)
	crane.free()
