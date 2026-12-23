extends "res://src/world/device.gd"

const Works := preload("res://src/world/salvage_works.gd")
const SCRAP := 4
const COGS := 2
const SPILL_M := 21.0
const MOUTH_M := 4.0
const ROLL_MPS := 2.0
# The two footings of the arch; the lane between them stays open.
# A footing is drawn from 7.9 m out to 13.3 m, and the lit channel a ball may follow runs at 8 m. Only the part from
# HIT_FROM_M out answers, so a ball in the channel passes by.
const HIT_FROM_M := 9.4
const HIT_TO_M := 13.3
const FOOT_HALF_Y := 1.9
const FOOT_HALF_Z := 2.9

var hit_from := HIT_FROM_M
var _works: Works
var _struck := Struck.new()


func _init() -> void:
	family = "secret"


func build() -> void:
	_works = Works.new()
	add_child(_works)
	# Hang the prompt over the lamp rail so the rider stays in view down the centre.
	prompt.offset = _works.prompt_offset()
	spent = ctx.build.scrapless() or used_before()
	_works.build(spent)


func terms() -> String:
	return "salvage lock"


func fire() -> bool:
	if spent:
		return false
	spent = true
	# Spill through the arch in the direction of travel, from either entrance.
	var along := global_basis.z.dot(ctx.player.planar_velocity())
	var side := -signf(along)
	if absf(along) < ROLL_MPS:
		side = 1.0 if to_local(ctx.player.shown_position()).z >= 0.0 else -1.0
	var way := -global_basis.z * side
	var start := global_position - way * MOUTH_M
	ctx.build.scrap.begin_batch()
	ctx.build.scrap.drop_line(start, way, SPILL_M, SCRAP, system.luck(id))
	ctx.build.scrap.drop_cogs_line(start, way, SPILL_M, COGS)
	ctx.build.scrap.end_batch()
	_works.release(side)
	return true


func tick(delta: float) -> void:
	if not spent:
		_watch_footings(delta)
	_works.step(delta, global_position.distance_squared_to(ctx.player.shown_position()) if not spent else INF)


# It gives and starts nothing but its spill, so a hit on a footing opens it as E does.
func _watch_footings(delta: float) -> void:
	var half := Vector3((HIT_TO_M - hit_from) * 0.5, FOOT_HALF_Y, FOOT_HALF_Z)
	var boxes: Array = [-1.0, 1.0].map(func(side: float):
		var out := side * (hit_from + half.x)
		return {"frame": global_transform.translated_local(Vector3(out, half.y, 0.0)), "half": half})
	var blow := _struck.ask(boxes, ctx.player.ball_position(), ctx.player.planar_velocity(), delta,
		float(spec.get("hard", Struck.HARD_SPEED)))
	if blow.is_empty() or not blow["hard"]:
		return
	if ctx.get("root") != null and ctx.root.get("presentation") != null:
		ctx.root.presentation.audio.play_at("world_fact", blow["at"], 0.0, 0.7, "SFX", "clank")
	system.fire(self)
