extends "res://src/world/device.gd"

const Works := preload("res://src/world/salvage_works.gd")
const Struck := preload("res://src/world/struck.gd")
const SCRAP := 4
const COGS := 2
const SPILL_M := 21.0
const MOUTH_M := 4.0
const ROLL_MPS := 2.0
# The two footings of the arch; the lane between them stays open.
const FOOT_X := 10.6
const FOOT_HALF := Vector3(2.7, 1.9, 2.9)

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
	var boxes: Array = [-FOOT_X, FOOT_X].map(func(x: float):
		return {"frame": global_transform.translated_local(Vector3(x, FOOT_HALF.y, 0.0)), "half": FOOT_HALF})
	var blow := _struck.ask(boxes, ctx.player.ball_position(), ctx.player.state.velocity, delta,
		float(spec.get("hard", Struck.HARD_SPEED)))
	if blow.is_empty() or not blow["hard"]:
		return
	if ctx.get("root") != null and ctx.root.get("presentation") != null:
		ctx.root.presentation.audio.play_at("world_fact", blow["at"], 0.0, 0.7, "SFX", "clank")
	system.fire(self)
