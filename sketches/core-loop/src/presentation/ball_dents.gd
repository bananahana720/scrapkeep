extends Node

# What the ball has been through stays on it. A hard knock against the world, or a blow that got through, leaves bare metal
# where it landed, and a slanting one a scrape that runs out along its way. They roll with the shell, last the whole run
# and go down with it. The run keeps them (run.extra), the shell's own shader draws them, and nothing is done between two hits.

const Handmade := preload("res://src/core/handmade.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")

const KEY := "ball_dents"
const MOST := BallLooks.DENTS
# Metres a second into the wall: the least that leaves a mark, and the most that makes one larger.
const FROM_SPEED := 14.0
const TO_SPEED := 42.0
# In shares of the ball's radius.
const SMALL := 0.24
const LARGE := 0.50
const LARGEST := 0.58
const SCRAPE := 0.62
# A second hit this near the first works on the same dent.
const NEAR := 0.60
const GROWS := 1.22
# The share of the hull a blow takes that dents like a wall at full speed.
const HARD_BLOW := 0.3
const LEAST_BLOW := 0.04

var _ctx


func setup(ctx_ref) -> void:
	_ctx = ctx_ref
	name = "BallDents"
	add_to_group(Handmade.FOLLOWERS)
	var events = _ctx.events
	events.bumped.connect(func(_at: Vector3, normal: Vector3, speed: float): knock(-normal, speed))
	events.player_blow.connect(_on_blow)
	for change: Signal in [events.run_started, events.stage_entered, events.heft_class_changed, events.heft_class_dropped]:
		change.connect(show_marks.unbind(SHOW_ARGS[change.get_name()]))


const SHOW_ARGS := {&"run_started": 1, &"stage_entered": 2, &"heft_class_changed": 2, &"heft_class_dropped": 2}


func handmade_changed() -> void:
	show_marks()


# `toward` points from the middle of the ball to where it was hit, in the world.
func knock(toward: Vector3, speed: float) -> void:
	if speed < FROM_SPEED or _on_foot():
		return
	var hard := clampf((speed - FROM_SPEED) / (TO_SPEED - FROM_SPEED), 0.0, 1.0)
	var way: Vector3 = _ctx.player.state.velocity.slide(toward)
	var slant := clampf(way.length() / (speed + way.length()) - 0.35, 0.0, 0.65) / 0.65
	_add(toward, lerpf(SMALL, LARGE, hard), way, SCRAPE * slant)


func _on_blow(blow: Dictionary) -> void:
	var from: Vector3 = blow.get("from", Vector3.INF)
	var share := float(blow.get("hull", 0.0)) / maxf(1.0, _ctx.run.max_hp)
	if share < LEAST_BLOW or not from.is_finite():
		return
	var toward: Vector3 = from - _ctx.player.shown_position()
	if toward.length_squared() > 0.01:
		_add(toward, lerpf(SMALL, LARGE, clampf(share / HARD_BLOW, 0.0, 1.0)), Vector3.ZERO, 0.0)


func _on_foot() -> bool:
	return _ctx.run == null or _ctx.root.screens != null and _ctx.root.screens.walking()


func _add(toward: Vector3, size: float, way: Vector3, length: float) -> void:
	var shell := HeroAssets.rolling_shell(_ctx.player)
	if shell == null or _ctx.run == null:
		return
	var turn := shell.global_basis.orthonormalized().inverse()
	var at := (turn * toward).normalized()
	var along := (turn * way).slide(at).normalized()
	_ctx.run.extra[KEY] = with(marks(), at, size, along, length)
	show_marks()


# The dents of this run: [x, y, z, size, way x, way y, way z, length], in the shell's own space.
func marks() -> Array:
	return kept(_ctx.run.extra.get(KEY) if _ctx.run != null else null)


# What a save says, without what is no dent.
static func kept(saved: Variant) -> Array:
	var out := []
	if saved is Array:
		for row in saved:
			if row is Array and row.size() == 8 and row.all(func(n): return (n is float or n is int) and is_finite(n)) and out.size() < MOST:
				out.append(row.duplicate())
	return out


# The same dents with one more. A hit beside an old one makes that one larger, and when the shell is full the smallest
# gives way to a larger one: late in a run only the worst are left to see.
static func with(old: Array, at: Vector3, size: float, way: Vector3, length: float) -> Array:
	var out := old.duplicate(true)
	var near := -1
	var least := -1
	for i in out.size():
		var there := Vector3(out[i][0], out[i][1], out[i][2])
		if there.distance_to(at) < NEAR and (near < 0 or there.distance_to(at) < Vector3(out[near][0], out[near][1], out[near][2]).distance_to(at)):
			near = i
		if least < 0 or out[i][3] < out[least][3]:
			least = i
	var row := [at.x, at.y, at.z, size, way.x, way.y, way.z, length]
	if near >= 0:
		out[near][3] = minf(LARGEST, maxf(size, out[near][3] * GROWS))
		if length > out[near][7]:
			for i in [4, 5, 6, 7]:
				out[near][i] = row[i]
	elif out.size() < MOST:
		out.append(row)
	elif size > out[least][3]:
		out[least] = row
	return out


func show_marks() -> void:
	var shell := HeroAssets.rolling_shell(_ctx.player)
	if shell != null:
		BallLooks.show_dents(shell, marks() if Handmade.dents else [])


# How deep in a dent the direction `n` lies on the shell, 0 for whole paint.
static func worn_at(rows: Array, n: Vector3) -> float:
	var out := 0.0
	for row in rows:
		var off := n.distance_to(Vector3(row[0], row[1], row[2]))
		out = maxf(out, 1.0 - smoothstep(row[3] * 0.8, row[3] * 1.4, off))
	return out
