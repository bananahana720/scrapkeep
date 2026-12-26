extends "res://src/build/rule_breakers/effect.gd"

# Scrap from beaten machines does not come to the ball. It clumps into one boulder that grows, and the ball rams it
# through the crowd like a second wrecking ball. What the boulder beats pays double into it. A slam beside it cashes it in.
# It has no body, so it never slows the ball and never hurts the player.
# Capped: one boulder, a full size, so many blows to one ram, and each machine once to a ram.

const TOUCH_M := 0.25
const NUDGE_OVER := 2.0
const STEEP := 0.5
const FALL := 30.0
const LOST_M := 40.0
const SHARDS := 26

var worth := 0
var speed := Vector3.ZERO
var _radius := 0.0
var _idle := 0.0
var _again := 0.0
var _hits := 0
var _struck := {}
var _own_blow := false
var _last_ground := Vector3.ZERO
var _rock: Node3D
var _band: MeshInstance3D
var _band_mat: StandardMaterial3D


func _ready() -> void:
	top_level = true
	visible = false
	ctx.build.scrap_taker = take
	ctx.events.slammed.connect(_on_slammed)
	_rock = Node3D.new()
	add_child(_rock)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var core := SphereMesh.new()
	core.radius = 0.86
	core.height = 1.72
	core.radial_segments = 10
	core.rings = 6
	piece(_rock, core, Palette.solid(Palette.RUST.darkened(0.35)))
	# Plates and bars pressed into it, of a radius of one.
	for i in SHARDS:
		var y := 1.0 - 2.0 * (float(i) + 0.5) / SHARDS
		var turn := float(i) * 2.39996
		var out := Vector3(cos(turn) * sqrt(1.0 - y * y), y, sin(turn) * sqrt(1.0 - y * y))
		var plate := BoxMesh.new()
		plate.size = Vector3(rng.randf_range(0.25, 0.62), rng.randf_range(0.12, 0.3), rng.randf_range(0.2, 0.55))
		var shard := piece(_rock, plate, Palette.solid([Palette.STEEL, Palette.COPPER, Palette.RUST, Palette.SAND][i % 4]), out * 0.84)
		shard.basis = Basis(Quaternion(Vector3.UP, out)) * Basis(Vector3.UP, rng.randf() * TAU)
	# The ring on the ground says it is the player's own, and runs shut as the boulder gets old.
	_band_mat = glow(Palette.ARC, 0.8)
	var band := TorusMesh.new()
	band.outer_radius = 1.0
	band.inner_radius = 0.9
	_band = piece(self, band, _band_mat)


func _exit_tree() -> void:
	if ctx.build.scrap_taker == take:
		ctx.build.scrap_taker = Callable()
	if worth > 0 and live():
		_pay(worth)


func radius() -> float:
	return _radius


func position_now() -> Vector3:
	return global_position


# Called for each beaten machine: (where, its scrap) -> how much of it goes into the boulder.
func take(at: Vector3, amount: int) -> int:
	if amount <= 0:
		return 0
	var kept := mini(amount, int(p("full")) - worth)
	if kept <= 0:
		return 0
	if worth == 0:
		_start(at)
	worth = mini(worth + kept * (2 if _own_blow else 1), int(p("full")))
	_idle = 0.0
	sound("scrap_tick", 2.0, 1.4 - 0.7 * worth / p("full"))
	return kept


# F11 in the test room.
func add(at: Vector3, amount: int) -> void:
	take(at, amount)


func _start(at: Vector3) -> void:
	_radius = p("least_radius")
	speed = Vector3.ZERO
	global_position = Vector3(at.x, _floor(at) + _radius, at.z)
	_last_ground = global_position
	reset_physics_interpolation()
	visible = true


func _physics_process(delta: float) -> void:
	if worth <= 0 or not live():
		return
	_again = maxf(0.0, _again - delta)
	_idle += delta
	_radius = move_toward(_radius, lerpf(p("least_radius"), p("full_radius"), sqrt(worth / p("full"))), delta * 2.5)
	_ram()
	_roll(delta)
	_bowl()
	_look(delta)
	if _idle >= p("idle_seconds"):
		_pay(roundi(worth * p("crumble_share")))
	elif global_position.y < _last_ground.y - LOST_M:
		global_position = _last_ground
		_pay(worth)


# The ball gives it a punt and rolls on as if nothing had been there.
func _ram() -> void:
	var gap: Vector3 = global_position - ctx.player.ball_position()
	if gap.length() > _radius + 1.0 + TOUCH_M:
		return
	var ball: Vector3 = ctx.player.state.velocity
	var way := Vector3(gap.x, 0.0, gap.z).normalized()
	var fast := Vector2(ball.x, ball.z).length()
	if Vector3(ball.x, 0.0, ball.z).dot(way) <= 0.0:
		return
	_idle = 0.0
	var on := Vector3(ball.x, 0.0, ball.z).normalized()
	if fast < p("ram_speed") or _again > 0.0:
		if speed.dot(on) < fast + NUDGE_OVER:
			speed = on * (fast + NUDGE_OVER) + Vector3.UP * speed.y
		return
	_again = p("ram_gap")
	_hits = 0
	_struck.clear()
	speed = (on + way * 0.35).normalized() * minf(p("most_speed"), fast * p("ram_gain")) + Vector3.UP * p("ram_lift")
	sound("slam_boom", 0.0, 1.5 - 0.8 * _radius / p("full_radius"))
	ctx.spawner.effects.spark(ctx.player.ball_position() + way, Palette.ARC)


func _roll(delta: float) -> void:
	speed.y -= FALL * delta
	var flat := Vector3(speed.x, 0.0, speed.z)
	var next := flat.move_toward(Vector3.ZERO, p("drag") * delta)
	speed = Vector3(next.x, speed.y, next.z)
	var from := global_position
	var to := from + speed * delta
	if next.length() > 0.5:
		var hit := _wall(from, from + next * delta + next.normalized() * _radius)
		if not hit.is_empty():
			var n := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
			if next.dot(n) < 0.0:
				speed = next.bounce(n) * p("bank_keeps") + Vector3.UP * speed.y
				to = from
				_struck.clear()
				sound("chain_crash", -2.0, 0.6)
	var floor_y := _floor(to)
	if to.y < floor_y + _radius:
		to.y = floor_y + _radius
		speed.y = maxf(0.0, -speed.y * 0.25) if speed.y < -6.0 else 0.0
		_last_ground = to
	global_position = to
	if next.length() > 0.1:
		_rock.basis = (Basis(Vector3.UP.cross(next).normalized(), next.length() * delta / _radius) * _rock.basis.orthonormalized()).orthonormalized()


func _bowl() -> void:
	var flat := Vector3(speed.x, 0.0, speed.z)
	if flat.length() < p("bowl_speed"):
		return
	for enemy in ctx.build.enemies_near(global_position, _radius + 2.0, 12):
		if _hits >= int(p("most_hits")):
			return
		if not is_instance_valid(enemy) or enemy.is_dead() or _struck.has(enemy.get_instance_id()):
			continue
		_struck[enemy.get_instance_id()] = true
		_hits += 1
		_idle = 0.0
		var side: Vector3 = enemy.global_position - global_position
		side.y = 0.0
		if throwable(enemy, 99.0):
			enemy.knock(flat.normalized() + side.normalized() * 0.6 + Vector3.UP * 0.35, flat.length() * 0.8 * float(enemy.weight))
		_own_blow = true
		ctx.build.item_hit(enemy, p("blow") + p("blow_per_speed") * flat.length() * _radius, "", item.id)
		_own_blow = false
		# A small loss for each one, so a long lane of them does end it.
		speed = Vector3(speed.x * 0.97, speed.y, speed.z * 0.97)


func _look(_delta: float) -> void:
	_rock.scale = Vector3.ONE
	_rock.basis = _rock.basis.orthonormalized().scaled(Vector3.ONE * _radius)
	var left := clampf(1.0 - _idle / p("idle_seconds"), 0.0, 1.0)
	_band.position = Vector3(0.0, _floor(global_position) - global_position.y + 0.12, 0.0)
	_band.scale = Vector3(1.0, 1.0, 1.0) * _radius * lerpf(1.0, 1.9, left)
	# The last three seconds blink slowly, twice a second at most.
	_band_mat.albedo_color.a = 0.8 if left > 0.3 or fposmod(_idle, 0.6) < 0.4 else 0.25


func _on_slammed(at: Vector3, _strength: float, _flatness: float) -> void:
	if worth > 0 and at.distance_to(global_position) <= _radius + p("cash_reach"):
		_pay(worth)


func _pay(amount: int) -> void:
	worth = 0
	visible = false
	_struck.clear()
	if amount > 0:
		ctx.build.scrap.drop(ctx.terrain.loot_point(global_position, ctx.player.ball_position()), amount, ctx.build.scrap_rng, true)
		sound("shatter", 0.0, 0.8)


func _floor(at: Vector3) -> float:
	return ctx.terrain.ground_below(at)


func _wall(from: Vector3, to: Vector3) -> Dictionary:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	return hit if not hit.is_empty() and absf(hit.normal.y) < STEEP else {}
