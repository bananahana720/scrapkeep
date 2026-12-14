extends Control

const Wordmark := preload("res://src/ui/wordmark.gd")
const STRIKE_S := 0.76
const HOLD_END_S := 2.18
const POSTER := """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D yard : source_color, filter_linear, repeat_disable;
uniform sampler2D pilot : source_color, filter_linear, repeat_disable;
uniform float draw_back = 0.0;
uniform float aperture = 0.0;
uniform vec2 hub;
uniform float heat = 0.0;
uniform float daylight = 0.0;

void fragment() {
	vec2 centre = vec2(0.65, 0.56);
	vec2 offset = UV - centre;
	vec2 sky = centre + offset * mix(0.93, 1.0, draw_back);
	vec2 face = centre + offset * mix(0.84, 1.0, draw_back);
	face.x -= 0.045 * (1.0 - draw_back);
	float perk = (1.0 - smoothstep(0.0, 0.26, face.y)) * (1.0 - smoothstep(0.83, 0.91, face.x));
	float ear = smoothstep(0.56, 0.72, face.x);
	face.x += perk * mix(-0.026, 0.019, ear) * (1.0 - smoothstep(0.0, 0.19, abs(draw_back - 0.23 - 0.1 * ear)));
	vec2 eyes = face * vec2(1600.0, 900.0);
	float gaze = 1.0 - smoothstep(0.49, 0.62, draw_back);
	face.x -= gaze * (0.006 * (1.0 - smoothstep(18.0, 44.0, distance(eyes, vec2(991.0, 427.0))))
		+ 0.003 * (1.0 - smoothstep(8.0, 24.0, distance(eyes, vec2(874.0, 429.0)))));
	vec4 portrait = texture(pilot, vec2((face.x - 0.375) * 1.6, face.y));
	vec3 ink = mix(texture(yard, sky).rgb, portrait.rgb, portrait.a * smoothstep(0.375, 0.38, face.x));
	vec2 glint = (face - vec2(0.581, 0.318)) * vec2(1.77778, 1.0);
	float spark = 1.0 - smoothstep(0.0, 0.18, abs(draw_back - 0.78));
	ink += vec3(1.0, 0.8, 0.42) * spark * (1.0 - smoothstep(0.0, 0.015, dot(glint, glint)));
	vec2 paper = UV * vec2(1600.0, 900.0);
	vec2 cell = fract(vec2(paper.x + paper.y, paper.x - paper.y) / 9.0) - 0.5;
	float shade = smoothstep(0.0, 0.32, ink.g) * (1.0 - smoothstep(0.32, 0.8, ink.g));
	ink *= 1.0 - shade * 0.31 * (1.0 - smoothstep(0.035, 0.095, dot(cell, cell)));
	ink *= mix(vec3(0.46, 0.61, 0.67), vec3(1.0), daylight);
	vec2 flare = (UV - hub) * vec2(1.1, 1.7);
	ink += heat * vec3(1.0, 0.56, 0.14) * max(0.0, 1.0 - length(flare) * 3.0);
	float edge = length((UV - vec2(0.60, 0.38)) * vec2(1.77778, 1.0)) - mix(-0.09, 1.33, aperture);
	float rim = 1.0 - smoothstep(0.0, 0.012, abs(edge - 0.008));
	ink = mix(ink, vec3(1.0, 0.61, 0.17), rim);
	ink += vec3(1.0, 0.83, 0.43) * (1.0 - smoothstep(0.0, 0.004, abs(edge)));
	ink += vec3(1.0, 0.59, 0.17) * (1.0 - smoothstep(0.0, 0.07, abs(edge)));
	COLOR *= vec4(ink, smoothstep(-0.002, 0.0, edge));
}
"""

const FORGE := """shader_type canvas_item;
render_mode unshaded;
uniform float beat = -1.0;
uniform float impact = 0.0;
void fragment() {
	float plate = clamp(floor((UV.x * 900.0 - 80.0) / 80.0), 0.0, 8.0);
	float order = 4.0 - abs(plate - 4.0);
	float seat = smoothstep(0.0, 0.28, beat - 0.11 * order);
	float travel = (1.0 - seat) * (mod(plate, 2.0) - 0.5);
	vec2 blank = vec2(UV.x, UV.y + travel * 0.58);
	vec4 metal = texture(TEXTURE, blank);
	float face = smoothstep(0.32, 0.74, metal.r);
	float heat = 1.0 - smoothstep(0.08, 0.93, seat);
	metal.rgb = mix(metal.rgb, vec3(1.0, 0.94, 0.61), face * max(heat, impact));
	float sweep = UV.x + UV.y * 0.09 - (beat - 1.02) * 1.68;
	metal.rgb += face * (1.0 - smoothstep(0.0, 0.13, abs(sweep))) * vec3(0.36, 0.44, 0.35);
	metal.a *= smoothstep(0.0, 0.31, seat);
	COLOR = metal;
}
"""

var _title: TextureRect
var _column: VBoxContainer
var _print: ShaderMaterial
var _shine: ShaderMaterial
var _sparks := Wordmark.Sparks.new()
var _clock := 0.0
var _pull := -1.0
var _opening := 0.0


func dress(title: TextureRect, column: VBoxContainer) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_column = column
	_title = title
	_shine = _ink(FORGE)
	_title.material = _shine
	var art := ColorRect.new()
	art.set_anchors_preset(PRESET_FULL_RECT)
	art.mouse_filter = MOUSE_FILTER_IGNORE
	art.show_behind_parent = true
	_print = _ink(POSTER)
	_print.set_shader_parameter("yard", load("res://assets/ui/yard_dawn.svg"))
	_print.set_shader_parameter("pilot", load("res://assets/ui/rivet_dawn.svg"))
	art.material = _print
	add_child(art)
	add_child(_sparks)
	_title.resized.connect(_pose)
	_pose()


func _ink(source: String) -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	surface.shader = Shader.new()
	surface.shader.code = source
	return surface


func ready_to_play(still: bool) -> void:
	_pull = 0.0
	if still:
		_title.material = null
		_sparks.hide()
		_print.set_shader_parameter("draw_back", 1.0)
		_print.set_shader_parameter("daylight", 1.0)
		set_process(false)
		queue_redraw()


func holding() -> bool:
	return is_processing() and _pull < HOLD_END_S


func unseal(progress: float) -> void:
	_title.material = null
	_opening = progress
	_sparks.modulate.a = 1.0 - progress
	_print.set_shader_parameter("aperture", smoothstep(0.0, 1.0, progress))
	_column.modulate.a = 1.0 - smoothstep(0.72, 0.88, progress)
	_pose()


func _pose() -> void:
	var tilt := 1.0 - smoothstep(0.0, 0.54, _opening)
	var punch := smoothstep(STRIKE_S - 0.12, STRIKE_S + 0.035, _pull)
	var settle := smoothstep(STRIKE_S + 0.035, STRIKE_S + 0.28, _pull)
	_title.pivot_offset = _title.size * Vector2(0.34, 0.5)
	_title.position.y = -_title.size.y * 0.31 * tilt
	_title.rotation = -0.062 * tilt
	_title.scale = Vector2.ONE * (1.0 + (-0.09 + 0.36 * punch - 0.16 * settle) * tilt)
	if size.x > 0.0 and size.y > 0.0:
		_print.set_shader_parameter("hub", _hub() / size)


func _hub() -> Vector2:
	return _title.get_global_transform() * (_title.size * Vector2(0.495, 0.46)) - global_position


func _process(delta: float) -> void:
	var previous := _clock
	_clock += delta
	_sparks.advance(delta)
	if _pull >= 0.0:
		_pull += minf(delta, 1.0 / 30.0)
		var impact := smoothstep(STRIKE_S - 0.07, STRIKE_S, _pull) * (1.0 - smoothstep(STRIKE_S, STRIKE_S + 0.27, _pull))
		_print.set_shader_parameter("draw_back", smoothstep(0.55, HOLD_END_S, _pull))
		_print.set_shader_parameter("daylight", smoothstep(STRIKE_S, STRIKE_S + 0.63, _pull))
		_print.set_shader_parameter("heat", impact)
		_shine.set_shader_parameter("beat", _pull)
		_shine.set_shader_parameter("impact", impact)
		_pose()
	if int(_clock * 60.0) != int(previous * 60.0):
		queue_redraw()


func _draw() -> void:
	if not is_processing():
		return
	if _pull < STRIKE_S + 0.65:
		_strike()


func _strike() -> void:
	var hub := _hub()
	var burst := clampf((_pull - STRIKE_S + 0.055) / 0.7, 0.0, 1.0)
	var charge := smoothstep(0.0, STRIKE_S, _pull)
	var radius := _title.size.y * (0.29 + 0.25 * charge + sqrt(burst))
	var gold := Color("ffc252", 1.0 - smoothstep(0.0, 0.58, burst))
	var turn := _clock * 1.7 + charge * PI
	if burst <= 0.0:
		_gather(hub, turn, radius, charge)
	for side in 3:
		var angle := turn + TAU * side / 3.0
		draw_arc(hub, radius, angle, angle + 1.86, 32, gold, 4.0, true)
		draw_arc(hub, radius * 0.85, angle, angle + 1.26, 24, gold, 1.5, true)
	if _pull < 0.62:
		var core := radius * (1.0 - smoothstep(0.36, 0.62, _pull))
		draw_circle(hub, core * 0.68, Color("0b252c"), true, -1.0, true)
		draw_circle(hub, core * 0.52, gold, false, 5.0, true)
		draw_circle(hub, core * 0.31, Color("fff3bd"), true, -1.0, true)
	if burst <= 0.0:
		return
	var spread := sqrt(burst)
	var flash := 1.0 - smoothstep(0.06, 0.55, burst)
	if flash > 0.0:
		for index in 24:
			var angle := TAU * (index + 0.35 * sin(index * 11.0)) / 24.0
			var axis := Vector2.from_angle(angle)
			var length := _title.size.x * (0.26 + 0.20 * spread + 0.09 * cos(index * 17.0))
			var span := axis.orthogonal() * (0.04 + 0.13 * fmod(index * 0.618, 1.0))
			var scale_to := Vector2(1.55, 0.86) * length
			var beam := PackedVector2Array([hub, hub + (axis + span) * scale_to, hub + (axis - span) * scale_to])
			var light := Color("fff5af", flash) if index % 3 else Color("ff862c", flash)
			draw_polygon(beam, PackedColorArray([light, Color(light, 0.0), Color(light, 0.0)]))
	var rays := PackedVector2Array()
	var colors := PackedColorArray()
	for index in 96:
		var reach := fmod(index * 0.437, 1.0)
		var direction := Vector2.from_angle(index * 2.4) * Vector2(1.0, 0.52)
		var tip := _title.size.x * spread * (0.38 + reach * 1.07)
		rays.append(hub + direction * tip * lerpf(reach * 0.6, 1.0, spread))
		rays.append(hub + direction * tip)
		colors.append(Color(1.0, 0.52 + 0.45 * reach, 0.22 + 0.52 * reach, 1.0 - burst))
	draw_multiline_colors(rays, colors, 3.0, true)


func _gather(hub: Vector2, turn: float, radius: float, charge: float) -> void:
	var trails := PackedVector2Array()
	var colors := PackedColorArray()
	var reach := Vector2(1.0, 0.73)
	for index in 72:
		var seed := fmod(index * 0.437, 1.0)
		var inward := clampf(charge * 1.35 - seed * 0.35, 0.0, 1.0)
		var angle := TAU * (index % 3) / 3.0 + turn * 0.36 + inward - seed * 1.9 + 0.16 * sin(index * 7.0)
		var distance := radius + (1.0 - inward) * _title.size.x * (0.12 + 0.45 * seed)
		trails.append(hub + Vector2.from_angle(angle - 0.08) * (distance + 22.0 * seed) * reach)
		trails.append(hub + Vector2.from_angle(angle) * distance * reach)
		colors.append(Color(1.0, 0.54 + 0.4 * seed, 0.24 + 0.5 * seed, sin((0.2 + 0.8 * inward) * PI)))
	draw_multiline_colors(trails, colors, 3.0, true)
