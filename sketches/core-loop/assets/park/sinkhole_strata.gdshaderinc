// The basalt beds around the waterline tilt back towards the old bore.
vec3 dip = vec3(.16, 1.0, -.092);
vec3 shale = vec3(.035, .048, .115);
vec3 ore = vec3(.19, .26, .36);
vec3 patina = vec3(.68, .41, .22);
vec3 mineral = vec3(.008, .21, .42);
float cavern = .93 - .41 * smoothstep(-88.0, -12.0, v_vertex.y);
#include "res://assets/park/quarry_beds.gdshaderinc"
