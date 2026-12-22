// The copper benches fall towards the skip road. The high wash still catches daylight.
vec3 dip = vec3(-.092, 1.0, .075);
vec3 shale = vec3(.095, .065, .088);
vec3 ore = vec3(.66, .245, .105);
vec3 patina = vec3(.86, .51, .26);
vec3 mineral = vec3(.028, .46, .64);
vec3 cavern_glow = vec3(.42, .86, 1.38);
float cavern = .84 * (1.0 - smoothstep(-95.0, 31.0, v_vertex.y));
#include "res://assets/park/quarry_beds.gdshaderinc"
