// The copper benches fall towards the skip road. Orange ore and green malachite strata band the cut walls.
vec3 dip = vec3(-.092, 1.0, .075);
vec3 shale = vec3(.24, .15, .105);
vec3 ore = vec3(.88, .38, .14);
vec3 patina = vec3(.16, .66, .46);
vec3 mineral = vec3(.14, .74, .52);
vec3 cavern_glow = vec3(.06, .035, .02);
float cavern = 0.0;
#include "res://assets/park/quarry_beds.gdshaderinc"
// Loose rock on landing hills catches warm light and reads slightly lighter than the flat benches.
float hill_slope = smoothstep(.025, .16, 1.0 - face.y) * (1.0 - smoothstep(.34, .60, 1.0 - face.y));
vec3 loose_copper = mix(vec3(.56, .36, .23), vec3(.82, .50, .29), smoothstep(.24, .76, talus.r));
ALBEDO = mix(ALBEDO * vec3(1.48, 1.18, 0.94), loose_copper * grain * 1.28, hill_slope * .78);
EMISSION += vec3(.065, .038, .022) * grain + seam * bank * vec3(.26, .13, .06) + loose_copper * hill_slope * .16;
