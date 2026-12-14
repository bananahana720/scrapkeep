extends Node

const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

# The foundry loses its warm work lights when the pressure seal blows. Keep
# the warning paint and the cockpit lamp on their own emissive materials.
const OPEN := 0
const DAY := 1
const LOOKS := {
	OPEN: {"ambient": Color("649fd0"), "fog": Color("32789e"), "density": 0.007,
		"sun": Color("5ad6ff"), "sun_energy": 0.74, "fill": Color("58fae2"), "fill_energy": 1.28},
	2: {"ambient": Color("9b91a7"), "fog": Color("c27150"), "density": 0.004,
		"sun": Color("ffb55f"), "sun_energy": 1.16, "fill": Color("ff8654"), "fill_energy": 0.91},
	3: {"ambient": Color("9698b6"), "fog": Color("a95b4b"), "density": 0.005,
		"sun": Color("ff8f55"), "sun_energy": 1.22, "fill": Color("fd613e"), "fill_energy": 0.95},
}

var _day := {}
var _from := {}
var _to := {}
var _look := DAY
var _mix := 1.0
var _guarded := false
var _env: Environment
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D


func bind(world: Node, environment: Environment) -> void:
	_env = environment
	_fill = world.get_node_or_null("SkyFill") as DirectionalLight3D
	for child in world.get_children():
		if child is DirectionalLight3D and child != _fill:
			_sun = child
			break


func step(phase: int, open: bool, delta: float) -> void:
	var next := OPEN if open else phase
	if _look == next and _mix >= 1.0 and (_look == DAY or _guarded == FlashGuard.on):
		return
	if _env == null or not is_instance_valid(_sun) or not is_instance_valid(_fill):
		return
	if _look != next or _guarded != FlashGuard.on:
		_guarded = FlashGuard.on
		_from = {"ambient": _env.ambient_light_color, "fog": _env.fog_light_color, "density": _env.fog_density,
			"sun": _sun.light_color, "sun_energy": _sun.light_energy, "fill": _fill.light_color, "fill_energy": _fill.light_energy}
		if _day.is_empty():
			_day = _from
			# Register only our channels. The preset stack restores the underlying
			# arena (including on retry or a quality change mid-stagger).
			GraphicsPreset.set_lighting(self, _env, {"ambient_light_color": _day.ambient, "fog_light_color": _day.fog, "fog_density": _day.density},
				[{"object": _sun, "values": {"light_color": _day.sun, "light_energy": _day.sun_energy}},
				{"object": _fill, "values": {"light_color": _day.fill, "light_energy": _day.fill_energy}}])
		_to = LOOKS.get(next, _day)
		_look = next
		_mix = 0.0
	var duration := 0.28 if open else 0.65
	_mix = minf(1.0, _mix + delta / (maxf(0.6, duration) if FlashGuard.on else duration))
	var t := smoothstep(0.0, 1.0, _mix)
	_env.ambient_light_color = _from.ambient.lerp(_to.ambient, t)
	_env.fog_light_color = _from.fog.lerp(_to.fog, t)
	_env.fog_density = lerpf(_from.density, _to.density, t)
	_sun.light_color = _from.sun.lerp(_to.sun, t)
	_sun.light_energy = lerpf(_from.sun_energy, FlashGuard.spike(_day.sun_energy, _to.sun_energy), t)
	_fill.light_color = _from.fill.lerp(_to.fill, t)
	_fill.light_energy = lerpf(_from.fill_energy, FlashGuard.spike(_day.fill_energy, _to.fill_energy), t)
	if _look == DAY and _mix >= 1.0:
		GraphicsPreset.release_lighting(get_instance_id())
		_day = {}
