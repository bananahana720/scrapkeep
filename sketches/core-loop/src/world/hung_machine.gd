extends RefCounted

# One machine that somebody else holds in the air: the magnet of a rake, or a perch. It is an ordinary enemy of ctx.spawner, so
# it can be hooked, rammed and shot, but it neither walks nor strikes while it hangs. The holder places it every tick.
# It ends in one of three ways, each told once: "killed" where it hung, "torn" off by a ball hanging on its line, or
# "let_go" because the ball has passed it. From the last two on it lives as any other of its kind.
# A machine the ball has passed stays at its work while a whole pack is on the ball already, unless the ball has hurt or
# hooked it: that one comes at once.
#
# Once beaten, wherever that was, it is marked in the list of what the park has given, and after Continue it does not come back.

const PackMuster := preload("res://src/combat/pack_muster.gd")

enum { ABSENT, HANGING, GONE }

const AWAKE_M := 260.0
# How long a line may hold before the ball's weight tears the machine off.
const BEAR_S := 0.8
# What a ball that smashed it by its line is thrown on with, and never more than the ball's own speed. It strikes upward, so
# without this it would land slower than it came.
const THROW_MPS := 7.0
# It drops once the ball has been this near and is this much farther off again.
const NEAR_M := 40.0
const PASSED_M := 14.0
# One that waited for room joins only while the ball is this near. Farther off it would come down to stand about.
const JOIN_M := 60.0
const GIVEN := "machine/"

signal ended(how: String, at: Vector3)

var phase := ABSENT
var kind := ""

var _ctx
var _holder := ""
var _body: Node3D
var _borne := 0.0
var _reeled := false
var _spared := false
var _nearest := INF
var _touched := false
var _passed := false


func _init(ctx_ref, holder_id: String, kind_name: String) -> void:
	_ctx = ctx_ref
	_holder = holder_id
	kind = kind_name
	if beaten(ctx_ref, holder_id):
		phase = GONE


static func beaten(ctx_ref, holder_id: String) -> bool:
	var given = ctx_ref.get("given")
	return given != null and given.taken(GIVEN + holder_id)


func holder() -> String:
	return _holder


func gone() -> bool:
	return phase == GONE


func hanging() -> bool:
	return phase == HANGING


# Burst where it hung, or torn off by the ball's line: not simply let go behind the ball.
func brought_down() -> bool:
	return phase == GONE and not _spared


# True while `enemy` hangs in such a grip, whoever holds it. One torn off or let go does not.
static func holds(enemy: Node) -> bool:
	return is_instance_valid(enemy) and enemy.get("hangs") == true


func body() -> Node3D:
	return _body if is_instance_valid(_body) else null


# From its middle down to its feet, as its own kind has it.
func half_height() -> float:
	var own = body().get("half_height") if body() != null else null
	return float(own) if own != null else 0.0


# True while the ball hangs on this machine by its line.
func hooked() -> bool:
	var kit = _ctx.player.kit
	return phase == HANGING and kit != null and bool(kit.hooked) and kit.anchor_body == _body


# Holds it at `at`, leaning by `lean`. It comes into being once the ball is near enough to see it.
func hold(at: Vector3, lean: Basis, delta: float) -> void:
	if phase == GONE:
		return
	if phase == HANGING and not is_instance_valid(_body):
		phase = ABSENT
	if phase == ABSENT:
		if _ctx.player.ball_position().distance_to(at) > AWAKE_M or _ctx.spawner == null:
			return
		_body = _ctx.spawner.spawn_enemy(kind, at)
		if _body == null:
			return
		_body.died.connect(_on_died, CONNECT_ONE_SHOT)
		_body.died.connect(_mark_beaten.unbind(2), CONNECT_ONE_SHOT)
		phase = HANGING
	_body.hang(at, lean, delta)
	_touched = _touched or hooked() or _hurt()
	_reeled = hooked() and _ctx.player.kit.smash_left > 0.0
	_borne = _borne + delta if hooked() and not _reeled else 0.0
	if _borne >= BEAR_S:
		_release("torn", Vector3.ZERO)
		return
	var away: float = _ctx.player.ball_position().distance_to(at)
	_nearest = minf(_nearest, away)
	if _nearest < NEAR_M and away > _nearest + PASSED_M and not hooked():
		if not _passed:
			_passed = true
			_ctx.events.hung_machine_passed.emit(_holder)
		if _touched or _wanted(away):
			let_go()


func _hurt() -> bool:
	return "hp" in _body and _body.hp < _body.max_hp


# There is a fight to join, and room in it.
func _wanted(away: float) -> bool:
	return away <= JOIN_M and _ctx.root.world.attackers() < PackMuster.MAX_PACK


func let_go(velocity := Vector3.ZERO) -> void:
	if phase == HANGING and is_instance_valid(_body):
		_release("let_go", velocity)


func _release(how: String, velocity: Vector3) -> void:
	phase = GONE
	_spared = how == "let_go"
	var at := _body.global_position
	_body.died.disconnect(_on_died)
	_body.unhang(velocity)
	_end(how, at)


func _mark_beaten() -> void:
	var given = _ctx.get("given")
	if given != null:
		given.take(GIVEN + _holder)


func _on_died(at: Vector3, _scrap: int) -> void:
	phase = GONE
	if _reeled:
		var way: Vector3 = _ctx.player.state.velocity * Vector3(1.0, 0.0, 1.0)
		_ctx.player.shove(way.limit_length(THROW_MPS))
	_end("killed", at)


func _end(how: String, at: Vector3) -> void:
	ended.emit(how, at)
	_ctx.events.hung_machine_ended.emit(_holder, how, at)
