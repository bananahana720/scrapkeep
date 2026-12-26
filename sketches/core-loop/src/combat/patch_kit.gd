extends Node

const LoosePaint := preload("res://src/core/loose_paint.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Weapons := preload("res://src/combat/weapons.gd")

# Patch's two hooks in a row, once a turn has replaced the wire they laid.
# - "tie_crash": the machine hooked last flies into the machine hooked now. One that is already broken
#   flies as a bale of its own scrap, so hook, smash, hook the next one throws something every time.
# - "tie_pin": the machine hooked last flies to the wall hooked now and hangs there.

var ctx
var combat
var _hooked: Node3D
var _hooked_at := Vector3.INF
var _idle := 0.0
var _flights: Array = []
var _pins: Array = []


func setup(ctx_ref, combat_ref) -> void:
	name = "PatchKit"
	ctx = ctx_ref
	combat = combat_ref
	ctx.player.line_tied.connect(_on_line_tied)
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): reset())
	ctx.events.stage_content_cleared.connect(func(_reason: String): reset())
	ctx.events.player_died.connect(reset)


func reset() -> void:
	_hooked = null
	_hooked_at = Vector3.INF
	for f in _flights:
		_scrap(f)
	_flights.clear()
	_pins.clear()


func flying() -> Array:
	return _flights.filter(func(f): return not f["bale"]).map(func(f): return f["body"])


func bales() -> Array:
	return _flights.filter(func(f): return f["bale"]).map(func(f): return f["body"])


func pinned() -> Array:
	return _pins.map(func(p): return p["body"])


# Whether a machine or a bale is on its way now.
func throwing() -> bool:
	return not _flights.is_empty()


# Whether a hook on what is marked now is the next step: first any machine that can be moved, then what the turn
# sends it into, another machine or a wall.
func hook_ties() -> bool:
	var aimed: Node3D = ctx.player.hook_marks()
	var crash: bool = ctx.player.tree.knob("tie_crash")
	if not _hooked_at.is_finite() or _idle >= Weapons.TIE_FRESH_S or (not crash and not _alive(_hooked)):
		return _movable(aimed)
	return _machine(aimed) and aimed != _hooked if crash else not _machine(aimed)


func _alive(body) -> bool:
	return is_instance_valid(body) and not DamageDoor.dead(body)


func _machine(body) -> bool:
	return _alive(body) and body.is_in_group("enemy")


# Bosses and rank machines stay where they are.
func _movable(body) -> bool:
	return _machine(body) and body.has_method("lets_through") and body.lets_through()


# The hook chain ends with a smash, so this asks only that the last machine was let go a moment ago.
func _on_line_tied(now: Node3D, at: Vector3) -> void:
	var last = _hooked
	var from := _hooked_at
	var fresh := _idle < Weapons.TIE_FRESH_S
	_hooked = now if _movable(now) else null
	_hooked_at = now.global_position if _hooked != null else Vector3.INF
	_idle = 0.0
	var into_machine := _machine(now)
	if not fresh or not from.is_finite() or into_machine != bool(ctx.player.tree.knob("tie_crash")):
		return
	if not _alive(last):
		if into_machine:
			_throw_bale(from, now)
		return
	if last == now:
		return
	_flights = _flights.filter(func(f): return f["body"] != last)
	_pins = _pins.filter(func(p): return p["body"] != last)
	_flights.append({"body": last, "into": now if into_machine else null, "at": at, "left": Weapons.TIE_SECONDS, "bale": false, "pin": not into_machine})
	combat.effects.arc(last.global_position, at, ctx.player.class_color())
	ctx.player.keep_chain()


func _throw_bale(from: Vector3, into: Node3D) -> void:
	var bale := MeshInstance3D.new()
	bale.name = "ScrapBale"
	bale.mesh = PropMeshes.bevel_prop_box(Vector3.ONE * Weapons.BALE_SIZE)
	bale.material_override = PropMeshes.weathered_material(Palette.BRASS, 0.6, 0.6)
	for side in [Vector3(1.06, 1.06, 0.16), Vector3(0.16, 1.06, 1.06)]:
		var band := MeshInstance3D.new()
		band.mesh = PropMeshes.bevel_prop_box(side * Weapons.BALE_SIZE)
		band.material_override = Palette.unshaded(ctx.player.class_color())
		bale.add_child(band)
	ctx.root.add_child(bale)
	LoosePaint.wear(bale)
	bale.global_position = from + Vector3.UP * Weapons.BALE_SIZE * 0.5
	_flights.append({"body": bale, "into": into, "at": into.global_position, "left": Weapons.TIE_SECONDS, "bale": true, "pin": false})
	combat.effects.arc(from, into.global_position, ctx.player.class_color())
	ctx.player.keep_chain()


func _scrap(f: Dictionary) -> void:
	if f["bale"] and is_instance_valid(f["body"]):
		f["body"].queue_free()


func step(delta: float) -> void:
	if _alive(_hooked):
		_hooked_at = _hooked.global_position
	_idle = 0.0 if ctx.player.kit.hooked else _idle + delta
	for i in range(_flights.size() - 1, -1, -1):
		if not _fly(_flights[i], delta):
			_scrap(_flights[i])
			_flights.remove_at(i)
	for i in range(_pins.size() - 1, -1, -1):
		var p: Dictionary = _pins[i]
		p["left"] = float(p["left"]) - delta
		if not _alive(p["body"]) or float(p["left"]) <= 0.0:
			_pins.remove_at(i)
			continue
		p["body"].end_throw()
		p["body"].velocity = Vector3.ZERO
		p["body"].global_position = p["at"]


# One step of a machine on its way. False once it is there, broken or out of time.
func _fly(f: Dictionary, delta: float) -> bool:
	var body = f["body"]
	if not f["bale"] and not _alive(body):
		return false
	var into = f["into"]
	if into != null and _alive(into):
		f["at"] = into.global_position
	var way: Vector3 = f["at"] - body.global_position
	var reach: float = (Weapons.BALE_SIZE * 0.5 if f["bale"] else combat.enemy_hull(body)) + Weapons.TIE_TOUCH
	if into != null and _alive(into):
		reach += combat.enemy_hull(into)
	f["left"] = float(f["left"]) - delta
	if way.length() <= maxf(reach, Weapons.TIE_SPEED * delta):
		_arrive(f)
		return false
	if float(f["left"]) <= 0.0:
		return false
	_trail(f, body.global_position, delta)
	# It flies high over the ball, where the player sees it, and comes down on the target.
	way.y += minf(Vector2(way.x, way.z).length() * Weapons.TIE_ARC, Weapons.TIE_ARC_TOP)
	if f["bale"]:
		body.global_position += way.normalized() * Weapons.TIE_SPEED * delta
		body.rotate(Vector3.RIGHT, Weapons.BALE_SPIN * delta)
		return true
	body.end_throw()
	body.velocity = way.normalized() * Weapons.TIE_SPEED
	body.move_and_slide()
	return true


# What flies draws a bright line behind it, so it reads among the scrap of a fight.
func _trail(f: Dictionary, at: Vector3, delta: float) -> void:
	f["trail"] = float(f.get("trail", 0.0)) - delta
	if float(f["trail"]) > 0.0:
		return
	if f.has("was"):
		combat.effects.arc(f["was"], at + Vector3.UP * 0.8, ctx.player.class_color())
	f["trail"] = Weapons.TIE_TRAIL_S
	f["was"] = at + Vector3.UP * 0.8


func _arrive(f: Dictionary) -> void:
	var body: Node3D = f["body"]
	var at: Vector3 = body.global_position
	var damage: float = Weapons.TIE_DAMAGE * combat.damage_mod(Weapons.ARC_CASTER)
	combat.effects.ring(at, Weapons.TIE_RADIUS, ctx.player.class_color())
	# A target that breaks meanwhile is gone too, so only the throw itself knows it was at a wall.
	if f["pin"]:
		body.knockdown(Weapons.PIN_SECONDS, Vector3.UP, 0.0)
		_pins.append({"body": body, "at": at, "left": Weapons.PIN_SECONDS})
	for other in combat.nearest_enemies(at, Weapons.TIE_RADIUS, 16):
		if not _alive(other):
			continue
		if not _movable(other):
			combat.strike(other, "arc", damage, "", "line")
			continue
		var aside: Vector3 = other.global_position - at
		var still: bool = f["pin"] or other == f["into"]
		combat.apply_kit_hit(other, "arc", damage, Vector3(aside.x, 0.0, aside.z).normalized() + Vector3.UP * 0.3,
			{"knock": 0.0 if still else Weapons.TIE_KNOCK, "source": "line", "impact": "arc"})
	ctx.player.keep_chain()
