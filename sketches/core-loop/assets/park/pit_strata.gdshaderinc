// The copper benches fall towards the skip road. The high wash still catches daylight.
vec3 dip = vec3(-.092, 1.0, .075);
vec3 shale = vec3(.095, .065, .088);
vec3 ore = vec3(.58, .198, .087);
vec3 patina = vec3(.78, .43, .21);
vec3 mineral = vec3(.005, .15, .23);
float cavern = .82 * (1.0 - smoothstep(-95.0, 31.0, v_vertex.y));
#include "res://assets/park/quarry_beds.gdshaderinc"
