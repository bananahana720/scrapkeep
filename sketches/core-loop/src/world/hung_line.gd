extends Node3D

# A cable from post to post across the way, with a machine kicking on a chain under its middle.
# One hung_rows entry of a park file places one. What becomes of the machine is told in hung_machine.gd.
# A row with `slides` hangs it low, in the ball's way: the chain runs on a trolley, up to that many metres to either side, to
# where the ball will come through.

const HungMachine := preload("res://src/world/hung_machine.gd")
const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")

const CHAIN_M := 6.0
const SWAY_S := 2.6
const SWAY_M := 1.8
const CALM_MPS := 2.5
const SAG_M := 1.6
const SAG_PARTS := 6
const LOW_SWAY_M := 0.7
const SLIDE_MPS := 7.0
const SLIDE_FROM_M := 130.0

var _ctx
var _yaw := Basis.IDENTITY
var _top := Vector3.ZERO
var _machine: HungMachine
var _beat := 0.0
var _reach_m := SWAY_M
var _slides := 0.0
var _slid := 0.0
var _chain: Node3D


static func rows_in(park: Dictionary) -> Array:
	return park.get("hung_rows", [])


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Hung_" + String(row.id)
	top_level = true
	_ctx = ctx_ref
	_yaw = Basis(Vector3.UP, deg_to_rad(float(row.yaw_deg)))
	_top = Vector3(row.at[0], _ctx.terrain.height(row.at[0], row.at[1]) + float(row.up_m) + CHAIN_M, row.at[1])
	_beat = float(row.beat)
	_slides = float(row.get("slides", 0.0))
	if _slides > 0.0:
		_reach_m = LOW_SWAY_M
	_machine = HungMachine.new(_ctx, String(row.id), String(row.kind))
	if draw:
		_build(float(row.span) * 0.5)


func machine() -> HungMachine:
	return _machine


func machine_point() -> Vector3:
	return _top + _yaw * (Vector3.RIGHT * _slid + Vector3.DOWN.rotated(Vector3.BACK, _lean()) * CHAIN_M)


func _lean() -> float:
	return asin(_reach_m / CHAIN_M) * sin(_beat)


# Where along the cable the ball will pass under it, as it rolls now.
func _coming() -> float:
	var at: Vector3 = (_ctx.player.ball_position() - _top) * _yaw
	var way: Vector3 = _ctx.player.state.velocity * _yaw
	if at.z >= 0.0 or at.z < -SLIDE_FROM_M or way.z < 1.0:
		return _slid
	return clampf(at.x - way.x / way.z * at.z, -_slides, _slides)


func _physics_process(delta: float) -> void:
	if _slides > 0.0 and _machine.hanging() and not _machine.hooked():
		_slid = move_toward(_slid, _coming(), SLIDE_MPS * delta)
	_beat = fposmod(_beat + TAU / SWAY_S * delta, TAU)
	if _machine.hooked() or _machine.phase == HungMachine.GONE:
		_reach_m = move_toward(_reach_m, 0.0, CALM_MPS * delta)
	_machine.hold(machine_point(), _yaw * Basis(Vector3.BACK, _lean()), delta)


func _process(_delta: float) -> void:
	if _chain != null:
		_chain.transform = Transform3D(_yaw * Basis(Vector3.BACK, _lean()), _top + _yaw * Vector3.RIGHT * _slid)


func _build(half: float) -> void:
	var kit := IndustrialKit.new()
	for end: float in [-half, half]:
		var foot := _top + _yaw * Vector3(end, 0.0, 0.0)
		var down: float = _ctx.terrain.height(foot.x, foot.z) - _top.y - 1.0
		IndustrialKit.beam(kit.paint, Vector3(end, SAG_M + 0.6, 0.0), Vector3(end, down, 0.0), 0.9)
		IndustrialKit.beam(kit.steel, Vector3(end, SAG_M, 0.0), Vector3(end * 1.14, down, 0.0), 0.3)
	var last := Vector3(-half, SAG_M, 0.0)
	for i in SAG_PARTS:
		var u := (i + 1) * 2.0 / SAG_PARTS - 1.0
		var next := Vector3(u * half, SAG_M * u * u, 0.0)
		IndustrialKit.beam(kit.steel, last, next, 0.18)
		last = next
	kit.mount(self, "Cable", "sluice").transform = Transform3D(_yaw, _top)
	var links := IndustrialKit.new()
	IndustrialKit.beam(links.steel, Vector3.ZERO, Vector3.DOWN * CHAIN_M, 0.16)
	IndustrialKit.beam(links.paint, Vector3(-0.5, 0.0, 0.0), Vector3(0.5, 0.0, 0.0), 0.5)
	_chain = links.mount(self, "Chain", "sluice")
