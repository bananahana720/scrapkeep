shader_type spatial;
render_mode cull_disabled;
uniform bool falling = true;
uniform vec2 drift = vec2(0.0);
global uniform float water_flow_scale;
const float FALL_SPEED = 2.4;
const float LEVEL = 0.05;
const float SLOPED = 0.15;
const float VERTICAL = 0.98;
varying vec3 at;
varying vec3 flow;
void vertex() {
 at = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
 vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
 float steep = sqrt(max(0.0, 1.0 - n.y*n.y));
 vec3 downhill = vec3(n.x*n.y, n.y*n.y - 1.0, n.z*n.y);
 float sloped = smoothstep(LEVEL, SLOPED, steep);
 vec3 fall_dir = mix(downhill, vec3(0.0, -1.0, 0.0), smoothstep(0.95, VERTICAL, steep));
 flow = fall_dir * FALL_SPEED * sloped + vec3(drift.x, 0.0, drift.y) * (1.0 - sloped);
}
vec3 shade(vec3 p) {
 float ribbons = sin(p.x*3.7+sin(p.y*0.23)+p.z*1.7)*0.5+0.5;
 float foam = pow(ribbons,6.0);
 float sheen = 0.5+0.5*sin(p.y*1.6+p.x*0.25);
 if (!falling) { foam = pow(0.5+0.5*sin(p.x*0.7+p.z*1.4+sin(p.x*0.2)),12.0); }
 return mix(vec3(0.065,0.23,0.24),vec3(0.63,0.81,0.76),foam*0.34+sheen*0.24+(falling ? 0.25 : 0.0));
}
void fragment() {
 ALBEDO = shade(at - flow * TIME * water_flow_scale);
 ROUGHNESS = 0.27;
 METALLIC = 0.12;
}
