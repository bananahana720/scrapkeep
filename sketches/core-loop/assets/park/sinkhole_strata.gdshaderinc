// The basalt beds around the waterline tilt back towards the old bore.
vec3 dip = vec3(.16, 1.0, -.092);
vec3 shale = vec3(.035, .048, .115);
vec3 ore = vec3(.24, .31, .41);
vec3 patina = vec3(.76, .47, .26);
vec3 mineral = vec3(.036, .50, .86);
float cavern = .93 - .38 * smoothstep(-88.0, -12.0, v_vertex.y);
#include "res://assets/park/quarry_beds.gdshaderinc"
