shader_type spatial;

// enamel.tres for a model whose planks are the floor of a fight: the same paint and texture, but the dark timber
// is old and wet, so the red danger marks on it stand out by brightness too. Rails, posts and lamp caps carry a
// far brighter vertex colour and keep it.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tiles_per_metre = 0.45;
uniform float normal_depth = 0.52;
// Linear, so 1.19 here is the 1.08 of enamel.tres.
uniform vec3 paint_tint = vec3(1.19);
uniform vec3 timber_tint = vec3(0.19, 0.245, 0.32);
// Red of the vertex colour: planks stay under the first, painted parts lie over the second.
uniform vec2 timber_under = vec2(0.30, 0.42);
// What wet boards throw back of the pale sky and the steam: a little everywhere, more at a flat angle, most along
// one edge of a post, so it reads as round timber. It is far under the sun's light, so it only shows in the shade,
// where joints and grain need it.
uniform vec3 sheen_colour = vec3(0.86, 1.0, 1.16);
// Mean brightness of albedo_tex, linear.
uniform float wood_mean = 0.69;
uniform float sheen = 0.0085;
uniform float sheen_flat = 0.010;
uniform float sheen_post = 0.13;
uniform vec2 lens_fade_m = vec2(3.0, 5.5);

varying vec3 v_pos;
varying vec3 v_weight;

void vertex() {
	vec3 side = abs(NORMAL);
	v_weight = side / dot(side, vec3(1.0));
	v_pos = VERTEX * tiles_per_metre * vec3(1.0, -1.0, 1.0);
	TANGENT = normalize(vec3(0.0, 0.0, -1.0) * side.x + vec3(1.0, 0.0, 0.0) * (side.y + side.z));
	BINORMAL = normalize(vec3(0.0, 1.0, 0.0) * (side.x + side.z) + vec3(0.0, 0.0, -1.0) * side.y);
}

vec4 three_sided(sampler2D tex) {
	return texture(tex, v_pos.xy) * v_weight.z + texture(tex, v_pos.xz) * v_weight.y
		+ texture(tex, v_pos.zy * vec2(-1.0, 1.0)) * v_weight.x;
}

void fragment() {
	float clear = smoothstep(lens_fade_m.x, lens_fade_m.y, length(VERTEX));
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (clear < 0.001 || clear < grain) { discard; }
	vec3 paint = three_sided(albedo_tex).rgb;
	float timber = 1.0 - smoothstep(timber_under.x, timber_under.y, COLOR.r);
	ALBEDO = paint * COLOR.rgb * mix(paint_tint, timber_tint, timber);
	float level = abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
	float edge = sheen_post * smoothstep(0.35, 0.95, NORMAL.x);
	float flat_view = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	float wood = dot(paint, vec3(0.2126, 0.7152, 0.0722)) / wood_mean;
	// The dark planks stay the darker ones.
	wood *= wood * mix(0.6, 1.0, smoothstep(0.12, 0.18, COLOR.r));
	EMISSION = sheen_colour * timber * wood * (sheen + flat_view * mix(edge, sheen_flat, level));
	NORMAL_MAP = three_sided(normal_tex).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	ROUGHNESS = three_sided(rough_tex).r;
	SPECULAR = 0.16;
	METALLIC = 0.0;
}
