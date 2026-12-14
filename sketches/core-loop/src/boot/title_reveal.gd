extends Control

const POSTER := """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D yard : source_color, filter_linear, repeat_disable;
uniform sampler2D pilot : source_color, filter_linear, repeat_disable;
uniform float draw_back = 0.0;
uniform float aperture = 0.0;

void fragment() {
	vec2 centre = vec2(0.65, 0.56);
	vec2 offset = UV - centre;
	vec2 sky = centre + offset * mix(0.93, 1.0, draw_back);
	vec2 face = centre + offset * mix(0.84, 1.0, draw_back);
	vec4 portrait = texture(pilot, vec2((face.x - 0.375) * 1.6, face.y));
	vec3 ink = mix(texture(yard, sky).rgb, portrait.rgb, portrait.a * smoothstep(0.375, 0.38, face.x));
	vec2 glint = (face - vec2(0.581, 0.318)) * vec2(1.77778, 1.0);
	float spark = 1.0 - smoothstep(0.0, 0.18, abs(draw_back - 0.78));
	ink += vec3(1.0, 0.8, 0.42) * spark * (1.0 - smoothstep(0.0, 0.015, dot(glint, glint)));
	vec2 paper = UV * vec2(1600.0, 900.0);
	vec2 cell = fract(vec2(paper.x + paper.y, paper.x - paper.y) / 9.0) - 0.5;
	float shade = smoothstep(0.0, 0.32, ink.g) * (1.0 - smoothstep(0.32, 0.8, ink.g));
	ink *= 1.0 - shade * 0.31 * (1.0 - smoothstep(0.035, 0.095, dot(cell, cell)));
	float edge = length(offset * vec2(1.77778, 1.0)) - mix(-0.09, 1.33, aperture);
	float rim = 1.0 - smoothstep(0.0, 0.012, abs(edge - 0.008));
	ink = mix(ink, vec3(1.0, 0.61, 0.17), rim);
	ink += vec3(1.0, 0.83, 0.43) * (1.0 - smoothstep(0.0, 0.004, abs(edge)));
	COLOR *= vec4(ink, smoothstep(-0.002, 0.0, edge));
}
"""

const GLEAM := """shader_type canvas_item;
render_mode unshaded;
uniform float sweep = -0.2;
void fragment() {
	float light = 1.0 - smoothstep(0.0, 0.14, abs(UV.x + UV.y * 0.09 - sweep));
	COLOR.rgb += light * smoothstep(0.36, 0.7, COLOR.r) * vec3(0.5, 0.46, 0.35);
}
"""

var _title: TextureRect
var _column: VBoxContainer
var _print: ShaderMaterial
var _shine: ShaderMaterial
var _clock := 0.0
var _pull := -1.0
var _opening := 0.0


func dress(title: TextureRect, column: VBoxContainer) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_column = column
	_title = title
	_shine = _ink(GLEAM)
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
	_title.resized.connect(_pose)
	_pose()


func _ink(source: String) -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	surface.shader = Shader.new()
	surface.shader.code = source
	return surface


func ready_to_play(reduced_motion: bool) -> void:
	_pull = 0.0
	if reduced_motion:
		set_process(false)
		queue_redraw()


func unseal(progress: float) -> void:
	_opening = progress
	_print.set_shader_parameter("aperture", smoothstep(0.0, 1.0, progress))
	_column.modulate.a = 1.0 - smoothstep(0.72, 0.88, progress)
	_pose()


func _pose() -> void:
	var tilt := 1.0 - smoothstep(0.0, 0.43, _opening)
	_title.pivot_offset = _title.size * Vector2(0.08, 0.62)
	_title.rotation = -0.064 * tilt
	_title.scale = Vector2.ONE * (1.0 + 0.48 * tilt)


func _process(delta: float) -> void:
	var previous := _clock
	_clock += delta
	if _pull >= 0.0:
		_pull += delta
		_print.set_shader_parameter("draw_back", 1.0 - pow(1.0 - minf(_pull / 1.86, 1.0), 2.0))
		_shine.set_shader_parameter("sweep", minf(1.4, _pull * 1.52 - 0.24))
	if int(_clock * 60.0) != int(previous * 60.0):
		queue_redraw()


func _draw() -> void:
	if not is_processing():
		return
	var streaks := PackedVector2Array()
	var colors := PackedColorArray()
	for index in 84:
		var depth := fmod(index * 0.618, 1.0)
		var phase := fmod(index * 0.391 + _clock * (0.14 + 0.42 * depth), 1.0)
		var height := fmod(index * 0.717, 1.0) + 0.21 - phase * 0.28
		var point := size * Vector2(phase, height)
		var trail := Vector2(1.0, -0.28) * (3.0 + 20.0 * depth * depth)
		var alpha := sin(phase * PI) * (1.0 - _opening) * (0.3 + depth * 0.7)
		streaks.append(point - trail)
		streaks.append(point)
		colors.append(Color(1.0, 0.48 + depth * 0.38, 0.2, alpha))
	draw_multiline_colors(streaks, colors, 2.5, true)
