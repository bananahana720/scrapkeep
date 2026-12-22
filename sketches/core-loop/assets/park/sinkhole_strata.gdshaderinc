// Dry volcanic basalt beds stay warm-charcoal and ochre; cold blue belongs exclusively to water.
vec3 dip = vec3(.16, 1.0, -.092);
vec3 shale = vec3(.032, .034, .042);
vec3 ore = vec3(.17, .14, .125);
vec3 patina = vec3(.48, .28, .15);
vec3 mineral = vec3(.24, .10, .035);
vec3 cavern_glow = vec3(.14, .11, .09);
float cavern = .93 - .38 * smoothstep(-88.0, -12.0, v_vertex.y);
#include "res://assets/park/quarry_beds.gdshaderinc"
