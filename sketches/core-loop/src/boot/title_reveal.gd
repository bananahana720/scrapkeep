extends Control

const Wordmark := preload("res://src/ui/wordmark.gd")
const STRIKE_S := 1.22
const OPEN_S := STRIKE_S + 0.91
const BURST_S := 1.36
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
	vec2 paper = UV * vec2(1600.0, 900.0);
	vec2 cell = fract(vec2(paper.x + paper.y, paper.x - paper.y) / 9.0) - 0.5;
	float shade = smoothstep(0.0, 0.32, ink.g) * (1.0 - smoothstep(0.32, 0.8, ink.g));
	ink *= 1.0 - shade * 0.31 * (1.0 - smoothstep(0.035, 0.095, dot(cell, cell)));
	ink *= mix(vec3(0.31, 0.43, 0.52), vec3(1.0), daylight);
	vec2 flare = (UV - hub) * vec2(1.1, 1.7);
	ink += heat * vec3(1.0, 0.56, 0.14) * max(0.0, 1.0 - length(flare) * 3.0);
	float edge = length((UV - vec2(0.59, 0.46)) * vec2(1.77778, 1.0)) - mix(-0.09, 1.33, aperture);
	float rim = 1.0 - smoothstep(0.0, 0.022, abs(edge - 0.010));
	float bloom = smoothstep(0.01, 0.18, aperture) * (1.0 - smoothstep(0.75, 1.0, aperture));
	ink = mix(ink, vec3(0.08, 0.25, 0.26), rim * 0.78);
	ink += vec3(1.0, 0.76, 0.36) * (1.0 - smoothstep(0.0, 0.012, abs(edge))) * (0.65 + 0.55 * bloom);
	ink += vec3(0.42, 0.76, 0.68) * (1.0 - smoothstep(0.0, 0.030, abs(edge - 0.008))) * (0.45 + 0.40 * bloom);
	ink += vec3(0.32, 0.21, 0.09) * (1.0 - smoothstep(0.0, 0.075, abs(edge))) * (0.75 + 0.45 * bloom);
	COLOR *= vec4(ink, smoothstep(-0.024, 0.006, edge));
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
	_shine = Wordmark.forge()
	_shine.set_shader_parameter("beat", _pull)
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
	return is_processing() and _pull < OPEN_S


func unseal(progress: float) -> void:
	_opening = progress
	_sparks.modulate.a = 1.0 - progress
	_print.set_shader_parameter("aperture", smoothstep(0.0, 1.0, progress))
	_column.visible = progress < 1.0
	_pose()


func _pose() -> void:
	var land := smoothstep(0.0, 0.63, _opening)
	var punch := smoothstep(STRIKE_S - 0.23, STRIKE_S + 0.035, _pull)
	var settle := smoothstep(STRIKE_S + 0.035, STRIKE_S + 0.265, _pull)
	_title.pivot_offset = _title.size * Vector2(lerpf(0.39, 0.5, land), 0.5)
	_title.position.y = -_title.size.y * 0.31 * (1.0 - land)
	_title.rotation = lerpf(-0.062, Wordmark.HERO_TILT, land)
	_title.scale = Vector2.ONE * lerpf(0.86 + 0.25 * punch - 0.055 * settle, Wordmark.HERO_SCALE, land)
	_shine.set_shader_parameter("height", minf(_title.size.y, _title.size.x / Wordmark.ASPECT))
	_shine.set_shader_parameter("crown", land)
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
		var impact := smoothstep(STRIKE_S - 0.07, STRIKE_S, _pull) * (1.0 - smoothstep(STRIKE_S, STRIKE_S + 0.69, _pull))
		_print.set_shader_parameter("draw_back", smoothstep(0.29, STRIKE_S + 0.09, _pull))
		_print.set_shader_parameter("daylight", smoothstep(STRIKE_S + 0.06, STRIKE_S + 0.49, _pull))
		_print.set_shader_parameter("heat", impact)
		_shine.set_shader_parameter("beat", _pull)
		_shine.set_shader_parameter("impact", impact)
		_pose()
	if int(_clock * 60.0) != int(previous * 60.0):
		queue_redraw()


func _draw() -> void:
	if not is_processing():
		return
	if _pull < STRIKE_S + BURST_S:
		_strike()


func _strike() -> void:
	var hub := _hub()
	var burst := clampf((_pull - STRIKE_S + 0.015) / BURST_S, 0.0, 1.0)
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
	if _pull < 0.92:
		var core := radius * (1.0 - smoothstep(0.54, 0.92, _pull))
		draw_circle(hub, core * 0.68, Color("0b252c"), true, -1.0, true)
		draw_circle(hub, core * 0.52, gold, false, 5.0, true)
		draw_circle(hub, core * 0.31, Color("fff3bd"), true, -1.0, true)
	if burst <= 0.0:
		return
	var spread := sqrt(burst)
	var flash := 1.0 - smoothstep(0.06, 0.79, burst)
	if flash > 0.0:
		var glow_r := _title.size.y * (0.65 + 0.85 * spread)
		for ring in 5:
			var frac := float(ring) / 4.0
			draw_circle(hub, glow_r * (1.15 - frac * 0.72), Color(1.0, 0.74 + frac * 0.22, 0.28 + frac * 0.48, flash * (0.045 + frac * 0.045)), true, -1.0, true)
		var wave_a := (1.0 - smoothstep(0.02, 0.62, burst)) * 0.85
		draw_circle(hub, _title.size.y * (0.48 + 1.55 * spread), Color(1.0, 0.91, 0.62, wave_a), false, 3.5 * (1.0 - burst * 0.7), true)
		for index in 24:
			var angle := TAU * (index + 0.35 * sin(index * 11.0)) / 24.0
			var axis := Vector2.from_angle(angle)
			var length := _title.size.x * (0.28 + 0.22 * spread + 0.10 * cos(index * 17.0))
			var span := axis.orthogonal() * (0.035 + 0.12 * fmod(index * 0.618, 1.0))
			var scale_to := Vector2(1.55, 0.86) * length
			var beam := PackedVector2Array([hub, hub + (axis + span) * scale_to, hub + (axis - span) * scale_to])
			var light := Color("fff7c2", flash * 0.78) if index % 3 else Color("ff9234", flash * 0.72)
			draw_polygon(beam, PackedColorArray([light, Color(light, 0.0), Color(light, 0.0)]))
	var rays := PackedVector2Array()
	var colors := PackedColorArray()
	var halo_colors := PackedColorArray()
	for index in 96:
		var reach := fmod(index * 0.437, 1.0)
		var direction := Vector2.from_angle(index * 2.4) * Vector2(1.0, 0.52)
		var tip := _title.size.x * spread * (0.38 + reach * 1.07)
		rays.append(hub + direction * tip * lerpf(reach * 0.62, 1.0, spread))
		rays.append(hub + direction * tip)
		var alpha := (1.0 - burst) * (0.55 + 0.45 * reach)
		colors.append(Color(1.0, 0.62 + 0.36 * reach, 0.28 + 0.58 * reach, alpha))
		halo_colors.append(Color(1.0, 0.48, 0.14, alpha * 0.28))
	draw_multiline_colors(rays, halo_colors, 5.5, true)
	draw_multiline_colors(rays, colors, 2.0, true)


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
