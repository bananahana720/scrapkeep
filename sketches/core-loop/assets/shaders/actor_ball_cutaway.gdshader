shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/roll_seam.gdshaderinc"
#include "res://assets/shaders/ball_dents.gdshaderinc"
#include "res://assets/shaders/fitting_sink.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform bool vertex_tint = false;
uniform float metal = 0.0;
uniform float rough = 0.8;
// Linear light, already multiplied by its energy.
uniform vec3 glow = vec3(0.0);
uniform vec3 lining : source_color = vec3(0.73, 0.85, 0.83);
// The inside of the plating is built, not bare: six longerons, two ring frames and a hub plate at
// each axle, in big shapes that still read at play size and show the roll.
uniform vec3 lining_frame : source_color = vec3(0.48, 0.62, 0.61);
// The marks on the far wall.
uniform vec3 wall_mark : source_color = vec3(0.42, 0.55, 0.55);
uniform vec3 lining_hub : source_color = vec3(0.70, 0.53, 0.32);
uniform vec3 ink : source_color = vec3(0.14, 0.16, 0.16);
uniform vec3 rim_bone : source_color = vec3(0.824, 0.773, 0.647);
uniform vec3 rim_sky : source_color = vec3(0.769, 0.824, 0.910);
uniform float window = 0.76;
uniform float ink_width = 0.035;
uniform float fringe = 0.11;
// The plated ball has an inside, drawn as lining; anything else shows no back face.
uniform bool inside = false;
// A part that rides the ball away from its centre is told where the centre is each frame.
uniform bool held = false;
uniform vec3 centre_at = vec3(0.0);
// A part of the shell whose own origin is off the ball's centre: the centre in its own space.
uniform vec3 centre_local = vec3(0.0);
// hero_assets' equipped paint: the tint takes where the vertex alpha says paint.
uniform vec4 paint_tint : source_color = vec4(1.0);
uniform vec4 lift : source_color = vec4(1.0);
uniform float paint_take = 0.0;
// The pilot's own enamel on the plating's paint-taking gores, in the vertex colours' own space.
uniform vec3 enamel = vec3(1.0);
uniform float enamel_take = 0.0;
// Only the rolling shell's paint carries contrasting panels.
uniform vec4 roll_panel : source_color = vec4(0.0);
// 1 on a hand-built ball: its own big, dark and warm paint (roll_paint), at rest too, and no pale sky light on the edge.
uniform float marked = 0.0;
// The pilot's own colour for the pale stripe; at alpha 0 it is the enamel.
uniform vec4 stripe : source_color = vec4(0.0);
// Above zero, everything farther than this from the line between the eye and the centre is cut, in the model's own units:
// the flat sides of the plating then end in a true circle. Its shadow keeps the full plating.
uniform float round_at = 0.0;
// Below 1 on an earned shell's fittings: from where they start to sink (fitting_sink.gdshaderinc).
uniform float sink_from = 1.0;
// The level part keeps what sits inside the ball (seat, controls): only what stands farther
// from the centre than this, in the model's own units, is cut.
uniform float keep_within = 0.0;
// ...except behind the pilot's back above the seat (the level part's own +Z and +Y past these),
// where only brackets and backrests stand: those count as outer kit at any distance.
// Kit is judged by the tube of sight the window opens (the plating's radius, in the model's
// units), not by its angle from the centre: a rod near the centre never reaches that angle, and
// a barrel that stands out past the ball reaches it while still beside the opening.
uniform float tube = 0.0;
const float STANDS_OUT = 1.15;
uniform bool back_is_kit = false;
// A small pilot's seat back is lowered to this height (the level part's own Y): every vertex of
// the seat back's slab above it is pressed down to it, so the back stays a closed box.
uniform float seat_back_top = 9.0;
uniform float back_above = -0.08;
uniform float back_behind = 0.05;
// hero_assets' plate map, laid on by the three axes as its own materials lay it.
uniform bool plated = false;
uniform sampler2D plate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float plate_scale = 0.667;

varying vec3 local_pos;
varying vec3 local_normal;
varying float world_up;
varying flat float model_scale;
varying vec3 from_centre;
varying flat vec3 camera_axis;
varying flat vec3 to_eye;
varying flat vec3 eye_from_centre;

void vertex() {
	if (VERTEX.y > seat_back_top && VERTEX.y < -0.05 && abs(VERTEX.x) < 0.26 && VERTEX.z > 0.13 && VERTEX.z < 0.27) {
		VERTEX.y = seat_back_top;
	}
	local_normal = NORMAL;
	if (sink_from < 1.0) {
		vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
		// A side pulled down lies flat, so it takes the light of the shell under it: with its old normal it shone pale.
		NORMAL = normalize(mix(NORMAL, normalize(VERTEX), min(1.0, 2.0 * fitting_sunk(VERTEX, eye, sink_from))));
		VERTEX = sink_fitting(VERTEX, eye, sink_from);
	}
	local_pos = VERTEX;
	world_up = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	model_scale = length(MODEL_MATRIX[0].xyz);
	vec3 centre = held ? centre_at : (MODEL_MATRIX * vec4(centre_local, 1.0)).xyz;
	eye_from_centre = CAMERA_POSITION_WORLD - centre;
	from_centre = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - centre;
	camera_axis = normalize(CAMERA_POSITION_WORLD - centre);
	to_eye = INV_VIEW_MATRIX[2].xyz;
}

void fragment() {
	// Only the shell has a lining. Reject the back faces of fittings before any paint samples.
	if (!FRONT_FACING && !inside) {
		discard;
	}
	if (round_at > 0.0 && !IN_SHADOW_PASS) {
		if (length(cross(normalize(from_centre - eye_from_centre), from_centre)) > round_at * model_scale) {
			discard;
		}
	}
	vec3 seat_pos = local_pos - centre_local;
	float radius_sq = dot(from_centre, from_centre);
	float seat_radius = keep_within * model_scale;
	bool cockpit = radius_sq < seat_radius * seat_radius;
	if (cockpit && back_is_kit && seat_pos.y > back_above && seat_pos.z > back_behind) {
		cockpit = false;
	}
	float facing = -1.0;
	if (!cockpit && IN_SHADOW_PASS) {
		// Light reaches the pilot through the near half. Tall fittings keep their full shadow.
		float reach = STANDS_OUT * model_scale;
		bool stands_out = tube > 0.0 && radius_sq > reach * reach;
		if (!stands_out && dot(from_centre, to_eye) > 0.0) {
			discard;
		}
	} else if (!cockpit) {
		if (tube > 0.0) {
			float along = dot(from_centre, camera_axis);
			if (along > 0.0) {
				vec3 across = from_centre - camera_axis * along;
				float width = tube * model_scale;
				facing = sqrt(max(0.0, 1.0 - dot(across, across) / (width * width)));
			}
		} else {
			facing = dot(normalize(from_centre), camera_axis);
		}
		if (facing > window) {
			discard;
		}
	}
	float edge = window - ink_width;
	if (FRONT_FACING) {
		vec3 base = tint.rgb;
		if (vertex_tint) {
			float takes = step(0.05, COLOR.a);
			vec3 own = mix(COLOR.rgb, enamel, enamel_take * takes);
			base *= mix(own * lift.rgb, paint_tint.rgb, paint_take * takes);
		}
		float rough_out = rough;
		float spec_out = 0.45;
		float metal_out = metal;
		if (plated) {
			vec3 weights = abs(local_normal);
			weights /= max(weights.x + weights.y + weights.z, 0.001);
			vec3 p = local_pos * plate_scale;
			vec3 plate_tex = texture(plate, p.yz).rgb * weights.x + texture(plate, p.xz).rgb * weights.y + texture(plate, p.xy).rgb * weights.z;
			base *= plate_tex;
			// Rubbed ridges stay satin while recessed paint/oil blotches stay matte.
			float plate_luma = dot(plate_tex, vec3(0.299, 0.587, 0.114));
			rough_out = clamp(rough + (0.68 - plate_luma) * 0.28, 0.34, 0.96);
			spec_out = mix(0.38, 0.62, smoothstep(0.55, 0.90, plate_luma));
		}
		vec3 emit = glow;
		if (roll_panel.a > 0.0) {
			float seam = roll_seam(seat_pos);
			float softness = max(fwidth(seam) * 0.75, 0.012);
			float panel = smoothstep(-softness, softness, seam);
			vec3 coat = mix(enamel * lift.rgb, paint_tint.rgb, paint_take);
			vec3 striped = mix(vec3(0.74, 0.70, 0.63), roll_panel.rgb, smoothstep(0.08 - softness, 0.08 + softness, seam));
			vec4 worn_paint = vec4(paint_tint.rgb, step(0.01, paint_take));
			// A paint the player chose keeps more of its own colour under the pale panels.
			base = mix(mix(base, coat, mix(0.56, 0.80, worn_paint.a)), striped, panel * mix(0.40, 0.18, worn_paint.a));
			if (marked > 0.0) {
				// Dents and rubbed ridges of the plating stay in sight under the paint.
				float worn = mix(0.72, 1.12, clamp(dot(base, vec3(0.299, 0.587, 0.114)) * 1.4, 0.0, 1.0));
				base = mix(base, roll_paint(seat_pos, mix(coat, stripe.rgb, stripe.a), worn_paint) * worn, marked);
			}
			emit += base * mix(0.06, 0.14, panel);
			rough_out = mix(rough_out, 0.54, panel);
			if (dent_count > 0) {
				vec3 push;
				vec4 dent = ball_dents(normalize(seat_pos), push);
				base = mix(base, vec3(0.050, 0.046, 0.042), dent.y);
				base = mix(base, mix(vec3(0.80, 0.77, 0.71), vec3(0.50, 0.48, 0.45), dent.z), dent.x);
				base = mix(base, ink * 0.3, dent.w);
				emit = mix(emit, base * 0.12, dent.x);
				metal_out = mix(metal_out, 0.12, dent.x);
				rough_out = mix(rough_out, 0.42, dent.x);
				NORMAL = normalize(NORMAL - (VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * push, 0.0)).xyz / model_scale * 0.55);
			}
		}
		bool on_ink = false;
		if (facing > edge) {
			base = ink;
			emit = vec3(0.0);
			rough_out = 0.92;
			on_ink = true;
		} else if (facing > edge - fringe) {
			// Subtle brushed-bone chamfer on the shoulder right outside the cutaway ink ring.
			float chamfer = smoothstep(edge - 0.018, edge - 0.002, facing);
			base = mix(base, rim_bone, chamfer * 0.48);
			rough_out = mix(rough_out, 0.46, chamfer);
			// Anti-aliased halftone dots that grow toward the ink line, fixed to the screen like print.
			vec2 cell = fract(FRAGCOORD.xy / 6.5) - 0.5;
			float grow = (facing - (edge - fringe)) / fringe;
			float dot_mask = smoothstep(grow * 0.56 + 0.07, grow * 0.56 - 0.07, length(cell));
			base = mix(base, ink, dot_mask);
			emit *= (1.0 - dot_mask);
			rough_out = mix(rough_out, 0.92, dot_mask);
		}
		if (!on_ink && !cockpit) {
			// Tight cool-sky Fresnel silhouette rim strictly on the outer crescent (ndv < 0.48):
			// keeps painted petrol/oxide gores saturated while cleanly separating even the dark lower
			// hemisphere off shadowed canyon floors.
			float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
			float crescent = clamp(1.0 - ndv / 0.48, 0.0, 1.0);
			float fresnel = crescent * crescent * (1.0 - 0.85 * marked);
			float sky_facing = clamp(world_up * 0.18 + 0.90, 0.78, 1.0);
			base = mix(base, rim_bone, fresnel * 0.28);
			emit += rim_sky * (fresnel * 0.46 * sky_facing);
		}
		// The backs of the outer fasteners catch the same cool bounce as the lining.
		if (!inside && !held && !back_is_kit) {
			float inner = smoothstep(0.25, 0.77, -facing);
			base = mix(base, lining_frame, inner * 0.80);
			emit += lining_frame * (inner * 0.48);
		}
		if (inside && facing > edge - 0.055 && !on_ink) {
			float lip = smoothstep(edge - 0.055, edge - 0.024, facing);
			base = mix(base, lining_hub, lip * 0.82);
			emit += lining_hub * (lip * 0.53);
			rough_out = mix(rough_out, 0.36, lip);
		}
		ALBEDO = base;
		METALLIC = metal_out;
		ROUGHNESS = rough_out;
		SPECULAR = spec_out;
		EMISSION = emit;
	} else {
		vec3 n = normalize(seat_pos);
		// Six ribs follow three diameters, spaced by 60 degrees around the axle.
		vec2 section = abs(n.yz);
		float longeron = min(section.y, abs(dot(section, vec2(0.8660254, -0.5)))) / max(length(section), 0.001);
		float frame = min(abs(abs(n.x) - 0.42), abs(n.x));
		// Keep the roll visible at the rim while the head and hands read against quiet enamel.
		float shoulder = 1.0 - smoothstep(0.28, 0.76, -facing);
		float rib = 1.0 - smoothstep(0.74, 1.0, min(longeron / 0.04815, frame / 0.029));
		vec3 wall = mix(lining, lining_frame, rib * shoulder);
		wall = mix(wall, lining_hub, smoothstep(0.93, 0.96, abs(n.x)) * shoulder);
		if (marked > 0.0) {
			// Behind the pilot the marks are only a darker wall, never pale: a white pilot must stay the brightest thing there.
			vec4 marks = roll_marks(n);
			wall = mix(wall, wall_mark, marked * max(max(marks.x, marks.y), max(marks.z, abs(marks.w))));
		}
		float sky = 0.0;
		if (dent_count > 0) {
			// From inside, a dent is a bulge lit from above, with a crease round its foot. A split lets the sky in.
			vec3 push;
			vec4 dent = ball_dents(n, push);
			float lit = (MODEL_MATRIX * vec4(push, 0.0)).y / model_scale;
			wall *= 1.0 - 0.80 * dent.y;
			wall *= 1.0 + clamp(lit, -1.0, 1.0) * mix(0.55, 0.30, step(0.0, lit)) - 0.22 * dent.x;
			sky = dent.w;
		}
		wall *= 1.0 - 0.30 * shoulder;
		ALBEDO = facing > edge ? ink : wall;
		EMISSION = facing > edge ? vec3(0.0) : mix(wall * (0.42 - 0.28 * shoulder), rim_sky * 0.95, sky);
		ROUGHNESS = 0.92;
	}
}
