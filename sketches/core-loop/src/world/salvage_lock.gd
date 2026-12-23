extends "res://src/world/device.gd"

const Works := preload("res://src/world/salvage_works.gd")
const SCRAP := 4
const COGS := 2
const SPILL_M := 21.0
const MOUTH_M := 4.0
const ROLL_MPS := 2.0

var _works: Works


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
	_works.step(delta, global_position.distance_squared_to(ctx.player.shown_position()) if not spent else INF)
