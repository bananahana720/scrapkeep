extends Node3D

# A strongroom across the road with a round door, and the road goes on behind it. Bolts hold the door: a shot or a blast
# that reaches it knocks one out, a thrown machine two, and without bolts it swings in by itself. The ball needs none
# of that: a shut door gives way before the touch, so no ball is ever stopped and none loses speed. But whoever rolls
# through gets `bolt_cogs` more for every bolt that was out before they came.
# The node looks along the road: local +z is the way the ball comes through.

const BallStep := preload("res://src/movement/ball_step.gd")
const Context := preload("res://src/core/context.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const VaultView := preload("res://src/world/vault_view.gd")

const BORE_R := VaultView.BORE_R
const BORE_Y := VaultView.BORE_Y
const HALF_WAY_M := VaultView.HALF_WAY_M
const WALL := VaultView.WALL
const ROOM := VaultView.ROOM
const SIDE_M := VaultView.SIDE_M
# The door gives way to a ball this near, by seconds of its own roll and by metres. Less than a metre is left at the touch.
const DOOR_Z := WALL.z * 0.5 + 0.5
const AHEAD_S := 0.06
const AHEAD_M := 2.0
const HIT_GAP_S := 0.28
const THROWN_MPS := 8.0
const THROWN_M := 3.0
const THROWN_BOLTS := 2
const NEAR_M := 110.0
const SWEEP_MAX_M := 8.0
const GIVEN := "vaults/"

signal opened(burst: bool)
signal robbed(cogs: int)

var view: VaultView
var bolts := 0
var open := false
var paid := false

var _ctx: Context
var _row := {}
var _door: StaticBody3D
var _last := Vector3.INF
var _since_hit := INF
# How many bolts were out when the door gave way.
var _earned := 0
var _thrown := {}


# As for the fender field: `ctx_ref` and `dress` may be left out, then there is only the rule.
func setup(ctx_ref: Context, row: Dictionary, ground: Callable, dress: Callable) -> void:
	name = "VaultRun"
	_ctx = ctx_ref
	_row = row
	top_level = true
	transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(row["way_deg"]))),
		Vector3(row["at"][0], ground.call(float(row["at"][0]), float(row["at"][1])), row["at"][1]))
	bolts = int(row["bolts"])
	_build_walls()
	if dress.is_valid():
		view = VaultView.new()
		add_child(view)
		view.build(bolts, dress)
	if _ctx != null:
		var _heard: int = _ctx.blast.connect(_on_blast)
		if _ctx.given.taken(GIVEN + String(row["id"])):
			_stand_robbed()


func _build_walls() -> void:
	var half := WALL.x * 0.5
	var top := BORE_Y + BORE_R * 0.8
	var solid := StaticBody3D.new()
	solid.name = "Walls"
	# Smooth steel: a ball that grazes a guide slides along it and keeps what it does not run into the wall.
	solid.physics_material_override = PhysicsMaterial.new()
	solid.physics_material_override.friction = 0.0
	add_child(solid)
	for side: float in [-1.0, 1.0]:
		_box(solid, Vector3(half - HALF_WAY_M, WALL.y, WALL.z), Vector3(side * (half + HALF_WAY_M) * 0.5, WALL.y * 0.5, 0.0))
		_box(solid, Vector3(SIDE_M, ROOM.y, ROOM.z), Vector3(side * (ROOM.x + SIDE_M) * 0.5, ROOM.y * 0.5, (WALL.z + ROOM.z) * 0.5))
		for inside: bool in [false, true]:
			_box(solid, VaultView.GUIDE, Vector3.ZERO)
			(solid.get_child(-1) as Node3D).transform = VaultView.guide(side, inside).translated_local(Vector3.UP * VaultView.GUIDE.y * 0.5)
		var end := CylinderShape3D.new()
		end.radius = VaultView.GUIDE_POST_R
		end.height = VaultView.GUIDE.y
		var post := CollisionShape3D.new()
		post.shape = end
		post.transform = VaultView.guide(side).translated_local(Vector3(0.0, VaultView.GUIDE.y * 0.5, -VaultView.GUIDE.z * 0.5))
		solid.add_child(post)
	_box(solid, Vector3(HALF_WAY_M * 2.0, WALL.y - top, WALL.z), Vector3(0.0, (WALL.y + top) * 0.5, 0.0))
	_door = StaticBody3D.new()
	_door.name = "Door"
	_door.set_meta("on_shot", _on_shot)
	add_child(_door)
	_box(_door, Vector3(BORE_R * 2.0, BORE_R * 2.0, 1.0), Vector3(0.0, BORE_Y, DOOR_Z))


static func _box(body: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	body.add_child(shape)


# A continued run finds the vault it has robbed open and empty.
func _stand_robbed() -> void:
	bolts = 0
	paid = true
	_unbar()
	if view != null:
		view.stand_open()


func _unbar() -> void:
	open = true
	_door.collision_layer = 0


func _physics_process(delta: float) -> void:
	if _ctx != null and _ctx.player != null:
		step(delta, _ctx.player.shown_position(), _ctx.player.state.velocity)


func step(delta: float, ball: Vector3, velocity: Vector3) -> void:
	_since_hit += delta
	var into := global_transform.affine_inverse()
	var now := into * ball
	var was := into * _last if BallStep.rolled(_last, ball, SWEEP_MAX_M) else now
	_last = ball
	if absf(now.x) < NEAR_M and absf(now.z) < NEAR_M:
		if not open:
			_meet(now, into.basis * velocity)
			_see_thrown()
		if open and not paid and (was.z < DOOR_Z) != (now.z < DOOR_Z) and absf(now.x) < HALF_WAY_M and now.y < BORE_Y + BORE_R:
			_pay(ball, velocity)
	if view != null:
		view.step(delta, bolts)


# The ball itself, from either side: the door gives way before the touch, however slow the ball is.
func _meet(now: Vector3, velocity: Vector3) -> void:
	var way := 1.0 if now.z < DOOR_Z else -1.0
	var gap := (DOOR_Z - now.z) * way
	if absf(now.x) < BORE_R and now.y < BORE_Y + BORE_R and gap < AHEAD_M + maxf(0.0, velocity.z * way) * AHEAD_S:
		_open()


func _on_shot(_bolt: Dictionary, _at: Vector3) -> void:
	strike(1)


func _on_blast(at: Vector3, radius: float) -> void:
	if at.distance_to(_door_at()) < radius + BORE_R:
		strike(1)


func _door_at() -> Vector3:
	return global_transform * Vector3(0.0, BORE_Y, DOOR_Z)


# A machine the player has thrown counts once for each flight.
func _see_thrown() -> void:
	if _ctx == null or _ctx.spawner == null or not _ctx.spawner.has_method("nearest_enemies"):
		return
	@warning_ignore("unsafe_method_access")
	for body: Node3D in _ctx.spawner.nearest_enemies(_door_at(), BORE_R + THROWN_M, 8):
		var enemy := body as Enemy
		if enemy == null:
			continue
		var id := enemy.get_instance_id()
		var flies: bool = enemy.knocked_speed() >= THROWN_MPS
		if flies and not _thrown.has(id):
			_since_hit = INF
			strike(THROWN_BOLTS)
		if flies:
			_thrown[id] = true
		else:
			var _gone := _thrown.erase(id)


# Knocks out bolts. Shots that come closer together than HIT_GAP_S count as one, so every pilot opens it at a like pace.
func strike(count: int) -> void:
	if open or _since_hit < HIT_GAP_S:
		return
	_since_hit = 0.0
	var before := bolts
	bolts = maxi(0, bolts - count)
	_sound(int(_row["bolts"]) - bolts, bolts == 0)
	if view != null:
		view.knock(before, bolts)
	if bolts == 0:
		_open()


func _open() -> void:
	var burst := bolts > 0
	_earned = int(_row["bolts"]) - bolts
	_unbar()
	if view != null:
		view.swing(burst)
	if burst:
		_sound(int(_row["bolts"]), true)
	bolts = 0
	opened.emit(burst)


func _pay(ball: Vector3, velocity: Vector3) -> void:
	paid = true
	var cogs := int(_row["cogs"]) + _earned * int(_row["bolt_cogs"])
	robbed.emit(cogs)
	if view != null:
		view.spill(_earned == int(_row["bolts"]))
	if _ctx == null:
		return
	_ctx.given.take(GIVEN + String(_row["id"]))
	var way := Vector3(velocity.x, 0.0, velocity.z).normalized()
	var reach: Array = _row["throw_m"]
	var scrap: ScrapField = _ctx.build.get("scrap")
	scrap.drop_cogs_line(ball + way * float(reach[0]), way, float(reach[1]) - float(reach[0]), cogs)


# Each bolt sounds one step higher, and the door brings the chord.
func _sound(rung: int, whole: bool) -> void:
	if _ctx == null or not "presentation" in _ctx.root:
		return
	var shown: Node = _ctx.root.get("presentation")
	var audio: Node = shown.get("audio") if shown != null else null
	if audio != null:
		@warning_ignore("unsafe_method_access")
		audio.vault_struck(rung - 1, _door_at(), whole)
