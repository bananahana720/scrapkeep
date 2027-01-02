extends "res://src/build/rule_breakers/effect.gd"

# Scrap from beaten machines clumps into one boulder that grows, and the ball rams it through the crowd like a second
# wrecking ball. What the boulder beats pays double into it. Five hoops hold it: each hard ram breaks one, and after
# the fifth it bursts on the next thing it hits. Slam beside it to burst it yourself; a full one then pays half as much again.
# With Wrong Way Down it is squash: rammed at a wall it makes that wall the ground and flies back, to be met and sent again. A rally
# played out to its last hoop pays half as much again too, however full it is.
# It has no body, so it never slows the ball and never hurts the player. Left alone it pays what it holds.

const ParkGiven := preload("res://src/core/park_given.gd")
const Accretion := preload("res://src/build/accretion.gd")

const TOUCH_M := 0.25
const NUDGE_OVER := 2.0
const STEEP := 0.5
const FALL := 30.0
const LOST_M := 40.0
const CHUNKS := 54
const BALL_M := 1.0
# Falling this fast it strikes what is under it, however slowly it rolls.
const DROPS_AT := 14.0
# While it stands between the eye and the ball only one hoop of it is drawn: five so near would be a cage. So much further off it goes solid again.
const CLEAR_M := 0.3
const CLEAR_MORE_M := 0.3
# Room kept free right around the eye, where even a small plate fills the picture.
const EYE_M := 2.0
const LOOSE_S := 0.4
# A loose one nearer to the eye than this is not drawn: it would ring the whole picture.
const LOOSE_OFF_EYE := 6.0
# It comes back from the wall in a low arc.
const BACK_LIFT := 5.0
# What a burst pays comes out over a few steps, so no single one has to make it all.
const PIECES_A_STEP := 16

var worth := 0
var speed := Vector3.ZERO
var hoops := 0
var _radius := 0.0
var _idle := 0.0
var _again := 0.0
var _hits := 0
var _struck := {}
var _own_blow := false
# Sent off by a ram and not banked yet: only then does a wall give it back.
var _sent := false
# In a game against a wall the last hoop goes off on that wall.
var _rally := false
var _smashing := false
var _last_ground := Vector3.ZERO
var _rock: Node3D
var _band: MeshInstance3D
var _band_mat: StandardMaterial3D
var _hoop_views: Array[MeshInstance3D] = []
var _hoop_mat: StandardMaterial3D
var _hoop_root: Node3D
var _clear := false
var _flying: MeshInstance3D
var _loose := Transform3D.IDENTITY
var _loose_spin := Vector3.UP
var _loose_left := 0.0
var _owed := 0
var _owed_at := Vector3.ZERO


func _ready() -> void:
	top_level = true
	visible = false
	hear(ctx.events.slammed, _on_slammed)
	hear(ctx.events.stage_cleared, _on_stage_cleared)
	_rock = Node3D.new()
	add_child(_rock)
	_press_scrap()
	# The ring on the ground says it is the player's own, and runs shut as the boulder gets old.
	_band_mat = glow(Palette.ARC, 0.8)
	_band = piece(self, hoop(1.0, 0.9), _band_mat)
	_hoop_root = Node3D.new()
	add_child(_hoop_root)
	_hoop_mat = Palette.solid(Palette.BRASS)
	for i in int(p("hoops")):
		var turn := PI * i / p("hoops")
		var view := piece(_hoop_root, hoop(1.07, 0.97), _hoop_mat)
		view.basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, PI / 2.0)
		_hoop_views.append(view)
	_flying = piece(self, hoop(1.07, 0.97), _hoop_mat)
	_flying.top_level = true
	_flying.visible = false


# The same scrap that sticks to the ball, pressed into a lump of a radius of one.
func _press_scrap() -> void:
	var core := SphereMesh.new()
	core.radius = 0.9
	core.height = 1.8
	core.radial_segments = 14
	core.rings = 8
	fix(_rock, core, Palette.solid(Palette.RUST.darkened(0.35)))
	var chunk := Accretion.plain_chunk()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = chunk.mesh
	many.instance_count = CHUNKS
	var size := 0.34 / maxf(0.01, chunk.mesh.get_aabb().size.length() * 0.5)
	for i in CHUNKS:
		var y := 1.0 - 2.0 * (float(i) + 0.5) / CHUNKS
		var turn := float(i) * 2.39996
		var out := Vector3(cos(turn) * sqrt(1.0 - y * y), y, sin(turn) * sqrt(1.0 - y * y))
		var lie := Basis(Quaternion(Vector3.UP, out)) * Basis(Vector3.UP, rng.randf() * TAU)
		many.set_instance_transform(i, Transform3D(lie.scaled(Vector3.ONE * size * rng.randf_range(0.8, 1.35)), out * 0.86))
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.material_override = chunk.material_override
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_rock.add_child(view)
	chunk.free()


func forget() -> void:
	_empty()
	_owed = 0


func _empty() -> void:
	worth = 0
	_loose_left = 0.0
	speed = Vector3.ZERO
	visible = false
	_sent = false
	_rally = false
	_smashing = false
	_struck.clear()


# Nobody is robbed: leaving the park, or taking the item off, pays what the boulder holds.
func _on_stage_cleared(_stage: int) -> void:
	_pay_at_once()


func _exit_tree() -> void:
	if not ctx.root.is_queued_for_deletion():
		_pay_at_once()
	super()


# As numbers, for a run that is closed and goes on later.
func as_it_stands() -> Dictionary:
	if worth + _owed <= 0:
		return {}
	return {"worth": worth, "hoops": hoops, "at": ParkGiven.spot(global_position), "owed": _owed, "owed_at": ParkGiven.spot(_owed_at)}


func stand_as_left(left: Dictionary) -> void:
	var at := ParkGiven.at_spot(left.get("at"), ctx.player.ball_position())
	_owed = maxi(0, _whole(left.get("owed")))
	_owed_at = ParkGiven.at_spot(left.get("owed_at"), at)
	var held := clampi(_whole(left.get("worth")), 0, int(p("full")))
	if held > 0:
		_start(at)
		worth = held
		hoops = clampi(_whole(left.get("hoops")), 0, int(p("hoops")))


static func _whole(value: Variant) -> int:
	return roundi(float(str(value))) if value is int or value is float else 0


func _pay_at_once() -> void:
	if worth + _owed > 0:
		ctx.run.add_scrap(worth + _owed, global_position)
	forget()


# True while it stands between the eye and the ball and is drawn as one hoop only.
func seen_through() -> bool:
	return _clear


func radius() -> float:
	return _radius


func full() -> bool:
	return worth >= int(p("full"))


# Another item throws it about. That breaks no hoop.
func fling(to: Vector3) -> void:
	speed = Vector3(to.x, maxf(to.y, speed.y) if to.y >= 0.0 else to.y, to.z)
	_smashing = false
	_idle = 0.0
	_struck.clear()
	_hits = 0


# Driven into the ground from up there it goes off where it lands.
func smash(to: Vector3) -> void:
	fling(to)
	_smashing = true


# Called for each beaten machine: (where, its scrap) -> how much of it goes into the boulder.
func take(at: Vector3, amount: int) -> int:
	var kept := mini(amount, int(p("full")) - worth)
	if kept <= 0:
		return 0
	if worth == 0:
		_start(at)
	worth = mini(worth + kept * (2 if _own_blow else 1), int(p("full")))
	_idle = 0.0
	if full():
		sound("shell_spring", 2.0, 1.4)
	else:
		sound("scrap_tick", 2.0, 1.4 - 0.7 * worth / p("full"))
	return kept


func _start(at: Vector3) -> void:
	_radius = p("least_radius")
	speed = Vector3.ZERO
	hoops = int(p("hoops"))
	global_position = Vector3(at.x, _floor(at) + _radius, at.z)
	_last_ground = global_position
	reset_physics_interpolation()
	visible = true


func _pour() -> void:
	var some := mini(_owed, PIECES_A_STEP)
	_owed -= some
	var field: Node3D = ctx.build.get("scrap")
	field.call("drop", _owed_at, some, ctx.build.get("scrap_rng"), true)


func _physics_process(delta: float) -> void:
	if _owed > 0 and live():
		_pour()
	if worth <= 0 or not live():
		return
	_again = maxf(0.0, _again - delta)
	_whip(delta)
	_idle += delta
	_radius = move_toward(_radius, lerpf(p("least_radius"), p("full_radius"), sqrt(worth / p("full"))), delta * 2.5)
	_ram()
	var banked := _roll(delta)
	_make_way()
	var struck := _bowl()
	if worth <= 0:
		return
	_look()
	if _smashing and speed.y >= 0.0:
		burst(p("full_bonus") if full() else 1.0)
		return
	if hoops <= 0 and (banked or struck and not _in_game() or flat(speed).length() < p("bowl_speed")):
		burst(p("full_bonus") if banked and _in_game() else 1.0)
	elif _idle >= p("idle_seconds"):
		_pay(worth)
	elif global_position.y < _last_ground.y - LOST_M:
		global_position = _last_ground
		_pay(worth)


func _in_game() -> bool:
	var wall := rules.item("wrong_way_down")
	return _rally and wall != null and int(wall.call("volleys")) > 0


# The ball gives it a punt and rolls on as if nothing had been there.
func _ram() -> void:
	var gap: Vector3 = global_position - ctx.player.ball_position()
	if gap.length() > _radius + BALL_M + TOUCH_M:
		return
	var ball: Vector3 = flat(ctx.player.state.velocity)
	var way := flat(gap).normalized()
	var fast := ball.length()
	if ball.dot(way) <= 0.0:
		return
	var on := ball.normalized()
	if fast < p("ram_speed") or _again > 0.0:
		if speed.dot(on) < fast + NUDGE_OVER:
			speed = on * (fast + NUDGE_OVER) + Vector3.UP * speed.y
		return
	_again = p("ram_gap")
	_smashing = false
	_idle = 0.0
	_hits = 0
	_struck.clear()
	hoops -= 1
	_snap(hoops)
	_sent = true
	var rod := rules.item("ramrod")
	if rod != null:
		rod.call("load_round", fast)
	speed = (on + way * 0.35).normalized() * minf(p("most_speed"), fast * p("ram_gain")) + Vector3.UP * p("ram_lift")
	sound("slam_boom", 0.0, 1.5 - 0.8 * _radius / p("full_radius"))
	sound("shatter", -6.0, 0.8 + 0.12 * (int(p("hoops")) - hoops))
	effects().call("spark", ctx.player.ball_position() + way, Palette.ARC)


# It never stands in the ball: whatever overlap is left, the boulder is the one that moves. With a wall behind it, up.
func _make_way() -> void:
	var gap: Vector3 = global_position - ctx.player.ball_position()
	var short := _radius + BALL_M - gap.length()
	if short <= 0.0:
		return
	var way := flat(gap)
	if way.length() < 0.05:
		way = -flat(ctx.player.state.velocity)
	way = way.normalized()
	if way != Vector3.ZERO and _wall(global_position, global_position + way * (short + _radius)).is_empty():
		global_position += way * short
	else:
		global_position.y += short
		speed.y = maxf(speed.y, 0.0)


# True when it has just banked off a wall.
func _roll(delta: float) -> bool:
	var banked := false
	speed.y -= FALL * delta
	var next := flat(speed).move_toward(Vector3.ZERO, p("drag") * delta)
	speed = Vector3(next.x, speed.y, next.z)
	var from := global_position
	var to := from + speed * delta
	if next.length() > 0.5:
		var struck_wall := _wall(from, from + next * delta + next.normalized() * _radius)
		if not struck_wall.is_empty():
			var face: Vector3 = struck_wall["normal"]
			var n := flat(face).normalized()
			if next.dot(n) < 0.0:
				speed = next.bounce(n) * p("bank_keeps") + Vector3.UP * speed.y
				to = from
				_struck.clear()
				banked = true
				sound("chain_crash", -2.0, 0.6)
				var wall := rules.item("wrong_way_down")
				_rally = wall != null and bool(wall.call("meet_boulder", struck_wall["position"], n, next.length(), _sent))
				_sent = false
				if _rally:
					speed.y = maxf(speed.y, BACK_LIFT)
	var floor_y := _floor(to)
	if to.y < floor_y + _radius:
		to.y = floor_y + _radius
		speed.y = -speed.y * 0.25 if speed.y < -6.0 else maxf(0.0, speed.y)
		_last_ground = to
	global_position = to
	if next.length() > 0.1:
		_rock.basis = (Basis(Vector3.UP.cross(next).normalized(), next.length() * delta / _radius) * _rock.basis.orthonormalized()).orthonormalized()
	return banked


# True when it has just struck a machine.
func _bowl() -> bool:
	var on := flat(speed)
	var pace := maxf(on.length(), -speed.y if speed.y < -DROPS_AT else 0.0)
	var any := false
	if pace < p("bowl_speed"):
		return false
	for enemy: Node3D in near(global_position, _radius + 2.0, 12):
		if _hits >= int(p("most_hits")):
			break
		if not is_instance_valid(enemy) or dead(enemy) or _struck.has(enemy.get_instance_id()):
			continue
		_struck[enemy.get_instance_id()] = true
		_hits += 1
		_idle = 0.0
		any = true
		if throwable(enemy, 99.0):
			shove(enemy, on.normalized() + flat(enemy.global_position - global_position).normalized() * 0.6 + Vector3.UP * 0.35, pace * 0.8)
		_own_blow = true
		hit(enemy, p("blow") + p("blow_per_speed") * pace * _radius)
		_own_blow = false
		# A small loss for each one, so a long lane of them does end it.
		speed = Vector3(speed.x * 0.97, speed.y, speed.z * 0.97)
	return any


# A hoop goes in one moment and whips away from the lump, which swells a little after it.
func _snap(which: int) -> void:
	if which < 0:
		return
	_loose = _hoop_views[which].global_transform
	_loose_left = LOOSE_S
	_loose_spin = Vector3(speed.z, 4.0, -speed.x).normalized()


func _whip(delta: float) -> void:
	_loose_left = maxf(0.0, _loose_left - delta)
	var lens := get_viewport().get_camera_3d()
	_flying.visible = _loose_left > 0.0 and (lens == null or lens.global_position.distance_to(_loose.origin) > _radius + LOOSE_OFF_EYE)
	if _flying.visible:
		var gone := 1.0 - _loose_left / LOOSE_S
		_flying.global_transform = Transform3D(_loose.basis.rotated(_loose_spin, gone * 4.0) * (1.0 + 0.9 * sqrt(gone)), _loose.origin + Vector3.UP * (5.0 * gone - 4.0 * gone * gone))


func _look() -> void:
	_rock.basis = _rock.basis.orthonormalized().scaled(Vector3.ONE * _radius)
	var left := clampf(1.0 - _idle / p("idle_seconds"), 0.0, 1.0)
	_hoop_root.basis = _rock.basis
	for i in _hoop_views.size():
		_hoop_views[i].visible = i < (mini(hoops, 1) if _clear else hoops)
	_hoop_mat.emission_enabled = full()
	_hoop_mat.emission = Palette.LEDGER_CREAM
	_hoop_mat.emission_energy_multiplier = 0.5
	_band.position = Vector3(0.0, _floor(global_position) - global_position.y + 0.12, 0.0)
	_band.scale = Vector3.ONE * _radius * lerpf(1.0, 1.9, left)
	# The last three seconds blink slowly, twice a second at most.
	_band_mat.albedo_color.a = 0.8 if left > 0.3 or fposmod(_idle, 0.6) < 0.4 else 0.25
	var lens := get_viewport().get_camera_3d()
	if lens == null:
		return
	var eye := lens.global_position
	var close_by := Geometry3D.get_closest_point_to_segment(global_position, eye, ctx.player.ball_position())
	var off := minf(close_by.distance_to(global_position), eye.distance_to(global_position) - EYE_M)
	_clear = off < _radius * 1.1 + CLEAR_M + (CLEAR_MORE_M if _clear else 0.0)
	_rock.visible = not seen_through()


func _on_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	if worth > 0 and strength >= p("least_strength") and at.distance_to(global_position) <= _radius + p("slam_reach"):
		burst(p("full_bonus") if full() else 1.0)


# Everything it holds flies out: the bigger it was, the wider and the harder.
func burst(bonus: float) -> void:
	var share := clampf(worth / p("full"), 0.0, 1.0)
	var at := global_position
	var reach := lerpf(p("burst_least"), p("burst_most"), share)
	var due := roundi(worth * bonus)
	_empty()
	flash(at, reach)
	sound("slam_boom", 2.0, 1.1 - 0.4 * share)
	# What the burst beats seeds the next boulder, at its plain worth.
	for enemy: Node3D in near(at, reach, int(p("most_hits"))):
		if throwable(enemy, 99.0):
			shove(enemy, flat(enemy.global_position - at).normalized() + Vector3.UP * 0.4, p("burst_push"))
		hit(enemy, lerpf(p("burst_blow_least"), p("burst_blow_most"), share))
	_drop(at, due)


func _pay(amount: int) -> void:
	var at := global_position
	_empty()
	_drop(at, amount)


func _drop(at: Vector3, amount: int) -> void:
	_owed += amount
	_owed_at = ctx.terrain.call("loot_point", at, ctx.player.ball_position())
	sound("shatter", 0.0, 0.8)


func _floor(at: Vector3) -> float:
	return ground_below(at)


func _wall(from: Vector3, to: Vector3) -> Dictionary:
	var struck_wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if struck_wall.is_empty():
		return {}
	var face: Vector3 = struck_wall["normal"]
	return struck_wall if absf(face.y) < STEEP else {}
