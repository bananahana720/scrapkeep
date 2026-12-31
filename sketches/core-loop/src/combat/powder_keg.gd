extends Node3D
# A keg of powder that left its cart. Whoever sent it off last owns it: a keg the ball has hit, or one that fell out of a
# broken cart, hurts only machines. It is a picture and a clock. It has no body, so it never slows the ball.

const Telegraph := preload("res://src/combat/telegraph.gd")
const Palette := preload("res://src/core/palette.gd")
const Foe := preload("res://src/combat/enemy.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")

# One of threat_grammar's OWNED_TONES, so the ring has the dashed edge of a mark that cannot hurt you.
const MINE := Palette.ARC
const RADIUS := 0.5
const HALF := 0.62
const REACH := 3.5
const GRAVITY := 22.0
const TUMBLES := 9.0

signal hit_crew(at: Vector3)

var size := 1.0
var _combat: Node
var _terrain: Object
var _ring: Telegraph
var _shell := MeshInstance3D.new()
var _wire := MeshInstance3D.new()
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _seconds := 0.0
var _age := 0.0
var _damage := 0.0
var _by_ball := true
var _turn := Basis.IDENTITY
var _axis := Vector3.RIGHT


func _init() -> void:
	top_level = true
	add_child(_shell)
	var line := CylinderMesh.new()
	line.top_radius = 0.035
	line.bottom_radius = 0.035
	line.height = 1.0
	line.radial_segments = 5
	line.rings = 0
	_wire.mesh = line
	_wire.material_override = Palette.solid(Palette.CHARCOAL)
	_wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wire.top_level = true
	add_child(_wire)


func _ready() -> void:
	set_physics_process(false)


func dress(look: MeshInstance3D, terrain_ref: Object, combat_ref: Node, body_size: float) -> void:
	_shell.queue_free()
	_shell = look
	add_child(look)
	_terrain = terrain_ref
	_combat = combat_ref
	size = body_size


# Where it lies when it rests on the ground.
func lying(at: Vector3) -> Vector3:
	return Vector3(at.x, Telegraph.ground_under(_terrain, at) + RADIUS * size, at.z)


# Its cart moves it: here it is, turned so far about the axle it rolls on.
func roll(at: Vector3, facing: Basis, turned: float) -> void:
	_turn = facing * Basis(Vector3.RIGHT, turned)
	_axis = facing.x
	global_transform = Transform3D(_turn.scaled(Vector3.ONE * size), at)


# The wire that runs back under the cart. It lies on the ground.
func wire_to(end: Vector3) -> void:
	var from := lying(global_position) + Vector3.DOWN * (RADIUS * size - 0.05)
	var way := lying(end) + Vector3.DOWN * (RADIUS * size - 0.05) - from
	_wire.visible = way.length() > 0.4
	if not _wire.visible:
		return
	var up := way.normalized()
	var side := up.cross(Vector3.UP).normalized() if absf(up.y) < 0.95 else Vector3.RIGHT
	_wire.global_transform = Transform3D(Basis(side, up, side.cross(up)).scaled_local(Vector3(1.0, way.length(), 1.0)), from + way * 0.5)


# It hurts the crew alone now, and goes off where it comes down. The blow is the player's only `by_ball`.
func send(world: Node, to: Vector3, seconds: float, radius: float, damage: float, by_ball := true) -> void:
	_wire.visible = false
	reparent(world)
	_from = global_position
	_to = lying(to)
	_seconds = seconds
	_damage = damage
	_by_ball = by_ball
	_age = 0.0
	var way := (_to - _from) * Vector3(1.0, 0.0, 1.0)
	if way.length() > 0.2:
		_axis = Vector3.UP.cross(way).normalized()
	_ring = Telegraph.own_ring(world, _terrain, to, radius, REACH, MINE) as Telegraph
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_age += delta
	var u := minf(1.0, _age / _seconds)
	var at := _from.lerp(_to, u) + Vector3.UP * GRAVITY * 0.5 * _seconds * _seconds * u * (1.0 - u)
	global_transform = Transform3D(Basis(_axis, TUMBLES * _age) * _turn.scaled(Vector3.ONE * size), at)
	if is_instance_valid(_ring):
		_ring.set_progress(u)
	if u >= 1.0:
		_blow()


func _blow() -> void:
	set_physics_process(false)
	var hit := false
	if is_instance_valid(_ring):
		for unit: Node3D in AttackBudget.nearby_units(_ring.center, _ring.radius + 2.0, get_tree(), "enemy"):
			var foe := unit as Foe
			if foe != null and not foe.is_dead() and _ring.contains(foe.global_position) and is_instance_valid(_combat):
				hit = true
				_combat.call(&"strike", foe, "shell", _damage, "", "" if _by_ball else "persistent_actor")
		show_blast(_combat, _ring.center, _ring.radius, MINE)
		_ring.queue_free()
	if hit:
		hit_crew.emit(global_position)
	queue_free()


static func show_blast(combat_ref: Node, at: Vector3, radius: float, tone: Color) -> void:
	if not is_instance_valid(combat_ref):
		return
	var effects: Node = combat_ref.get("effects")
	if effects != null:
		effects.call(&"blast", at, radius, "wood")
		effects.call(&"ring", at, radius, tone)
