extends SceneTree

# What a box asks of the ball that rams it (ram_rule.gd), in the parks a player gets, with the real ball. Run it with
# --table=park at --fixed-fps 60, 90 and 120.
# - A box, whoever built it, opens at 65 % of cruise into its face and stands at less; the same for a cracked wall
#   across a way.
# - A ram that fails says so in each world: one sound, and strokes round the place to hit that are gone soon.
# - A ball that lies before a box, or passes along its face, is told nothing.
# - A box with a risk inside opens only for a ram that is meant: not for a ball thrown at it with no stick held, nor
#   for one that slides along its face.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RamRule := preload("res://src/world/ram_rule.gd")
const CrackedCache := preload("res://src/world/cracked_cache.gd")

const FROM_M := 2.6
const UNDER := 8.0
const OVER := 10.2
const RISKY := 13.2

var _t := T.new("ram_rule_test")
var _game
var _widest := 0.0
var _narrowest := INF
var _said := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.events.verb_failed.connect(func(verb: String, reason: String, _at: Vector3) -> void:
		_said += int(verb == "roll" and reason == "under_bar"))
	var risky := 0
	for stage in [1, 2, 3, 4, 5, 6]:
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 5 * Engine.physics_ticks_per_second:
			await physics_frame
		var boxes := _boxes(stage)
		_t.check("stage %d has boxes of both makes" % stage, boxes.any(func(b): return b.made == "site") and boxes.any(func(b): return b.made == "device"), str(boxes.map(func(b): return b.name)))
		var done := {}
		for box: Dictionary in boxes:
			if box.risk:
				risky += 1
				await _risk(box)
			elif not done.has(box.made):
				done[box.made] = true
				await _plain(box)
	_t.check("two boxes with a risk were tried", risky >= 2, str(risky))
	_game.free()
	quit(_t.verdict())


func _boxes(stage: int) -> Array:
	var found := []
	for s in _game.world.activities.sites:
		if is_instance_valid(s) and s.wall != null and not s.done and not s.rule.has("boost_only") and not s.has_meta("front_state"):
			found.append({"name": String(s.name), "made": "site", "risk": false, "node": s, "face": s.global_position + s.global_basis.z * 0.5,
				"out": s.global_basis.z.normalized(), "open": func() -> bool: return s.done})
	for d in _game.world.interact.devices:
		if d is CrackedCache and d.waits_for_ram():
			found.append({"name": String(d.id), "made": "device", "risk": d.spec.has("risk"), "node": d, "face": d.ram_face().origin,
				"out": d.global_basis.z.normalized(), "open": d.broken})
	var built = _game.world.contraptions.get(stage)
	for w: Dictionary in built.walls if built != null else []:
		if w["spec"].get("break_at_cruise", true) and not w["broken"]:
			var out: Vector3 = w["body"].global_basis.z.normalized()
			found.append({"name": String(w["spec"]["id"]), "made": "wall", "risk": false, "node": w["body"], "face": w["body"].global_position + out * float(w["spec"]["size"].z) * 0.5,
				"out": out, "open": func() -> bool: return w["broken"]})
	return found


func _plain(box: Dictionary) -> void:
	var name := "%s (%s)" % [box.name, box.made]
	await _throw(box, 0.0, 0.0, false)
	_t.eq("%s says nothing to a ball that lies before it" % name, _said, 0)
	await _throw(box, UNDER, 80.0, false)
	_t.eq("%s says nothing to a ball that passes along it" % name, _said, 0)
	var seen: int = await _throw(box, UNDER, 0.0, false)
	_t.check("%s stands at %.1f m/s, knocks once and shows where to hit" % [name, UNDER], not box.open.call() and _said == 1 and seen == 1, "open %s, %d knocks, %d marks" % [box.open.call(), _said, seen])
	_t.check("%s: the strokes rush in from outside and come to rest" % name, _widest >= RamRule.MARK_FROM * 0.95 and is_equal_approx(_narrowest, 1.0),
		"from %.2f to %.2f times" % [_widest, _narrowest])
	_t.eq("%s: the strokes are gone soon" % name, _marks(box), 0)
	await _throw(box, OVER, 0.0, false)
	_t.check("%s opens at %.1f m/s with no word" % [name, OVER], box.open.call() and _said == 0, "open %s, %d knocks" % [box.open.call(), _said])


func _risk(box: Dictionary) -> void:
	await _throw(box, OVER, 0.0, true)
	_t.check("%s stands at %.1f m/s" % [box.name, OVER], not box.open.call())
	await _throw(box, RISKY, 0.0, false)
	_t.check("%s stands when a ball is thrown at it" % box.name, not box.open.call())
	await _throw(box, 22.0, 55.0, true)
	_t.check("%s stands when a ball slides along it" % box.name, not box.open.call())
	await _throw(box, RISKY, 0.0, true)
	_t.check("%s opens for a ram that is meant" % box.name, box.open.call())


# Sends the ball at the face from FROM_M off, `deg` from the side, the stick held at the face or let go, and waits until
# the marks are gone. Returns the most marks seen at once.
func _throw(box: Dictionary, speed: float, deg: float, held: bool) -> int:
	var out: Vector3 = box.out
	# The ball is held still meanwhile: before some boxes it would roll down to them.
	var rest: Vector3 = _game.ctx.terrain.drop_point(box.face.x + out.x * 14.0, box.face.z + out.z * 14.0, 1.0)
	for i in int((RamRule.GAP_S + 0.2) * Engine.physics_ticks_per_second):
		_game.player.reset_to(rest, Vector3.ZERO)
		await physics_frame
	_said = 0
	_widest = 0.0
	_narrowest = INF
	var way := -out.rotated(Vector3.UP, deg_to_rad(deg))
	var from: Vector3 = box.face - way * FROM_M if deg < 70.0 else box.face + out * 1.6 - way * FROM_M
	_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.0), way * speed)
	_game.camera.snap(way)
	_game.player.source.hold = {"move": Vector2(0.0, 1.0)} if held else {}
	var most := 0
	for i in int(2.0 * Engine.physics_ticks_per_second):
		await physics_frame
		most = maxi(most, _marks(box))
		for mark: Node3D in box.node.find_children("RamMark*", "MeshInstance3D", false, false):
			_widest = maxf(_widest, mark.scale.x)
			_narrowest = minf(_narrowest, mark.scale.x)
		if i >= Engine.physics_ticks_per_second / 2:
			_game.player.source.hold = {}
			_game.player.reset_to(rest, Vector3.ZERO)
	return most


func _marks(box: Dictionary) -> int:
	return box.node.find_children("RamMark*", "MeshInstance3D", false, false).size()
