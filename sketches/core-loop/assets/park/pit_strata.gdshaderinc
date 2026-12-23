#include "res://assets/park/far_walls.gdshaderinc"
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
vec3 facet = world_facet(p, face);
vec4 field = world_deposit_at(p);
vec4 masks = world_deposit_masks(p, field, 0.0);
// The incline's rails run on the falls only. On the flat a road is what the park file draws. Wheels carry
// both over the kink where a fall begins, here a few metres and there not at all.
vec2 dragged = vec2(world_patch(p.xz * 0.19 + 5.0), world_patch(p.xz * 0.19 + 27.0)) - 0.5;
dragged += 0.3 * (vec2(world_patch(p.xz * 0.87 + 1.0), world_patch(p.xz * 0.87 + 14.0)) - 0.5);
float fall = world_deposit_at(p + vec3(dragged.x, 0.0, dragged.y) * 14.0).b;
// Under a haul road that comes down to a fall they lead on in under its gravel.
float brow = masks.r > 0.0 ? mine_brow(p, field.r) : 0.0;
masks.r *= max(smoothstep(0.10, 0.24, fall), smoothstep(0.08, 0.45, brow));
Surface loose = mine_ground(world_ground(p, face, masks, 0.0), p, face, fall, field.r, brow);
Surface cut = world_rock(p, face, 0.62, 0.0);
float rock = 1.0 - smoothstep(0.47, 0.75, facet.y + 0.24 * (loose.occlusion - cut.occlusion));
float copper = smoothstep(0.04, 0.23, color_map.g - color_map.r);
vec3 ore = mix(cut.albedo, vec3(0.083, 0.185, 0.158), copper * (1.0 - cut.occlusion));
ALBEDO = mix(loose.albedo, ore, rock);
NORMAL = normalize(mat3(VIEW_MATRIX) * mix(loose.normal, cut.normal, rock));
NORMAL_MAP = vec3(0.5, 0.5, 1.0);
NORMAL_MAP_DEPTH = 0.0;
ROUGHNESS = mix(loose.roughness, cut.roughness, rock);
SPECULAR = 0.26;
AO = mix(loose.occlusion, cut.occlusion, rock);
AO_LIGHT_AFFECT = 0.46;
