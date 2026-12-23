shader_type spatial;
render_mode cull_disabled;
uniform bool falling = true;
// Falling water: its colour in the gaps and where it breaks white.
uniform vec3 deep = vec3(0.055, 0.21, 0.27);
uniform vec3 broken = vec3(0.79, 0.94, 0.90);
// Horizontal drift (m/s) for water with no slope to run down; set where the surface is built.
uniform vec2 drift = vec2(0.0);
// 1.0, or less under reduced motion (SpillwayScenery.set_water_calm).
global uniform float water_flow_scale;
// SpillwayScenery.flow_at mirrors this flow; tests/water_flow_test.gd pins the two together.
const float FALL_SPEED = 2.4;
// Below this sine of the slope a face is level water: it drifts and does not fall, so the few
// degrees of tilt in a level mesh do not give neighbouring vertices different flows that would
// shear the pattern as time runs.
const float LEVEL = 0.05;
const float SLOPED = 0.15;
// Above this sine of the slope (~78.5 deg) a sheet falls straight down so faceted vertical
// sheets share one flow and never shear over time.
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
float grain(vec2 cell) {
 vec3 p = fract(cell.xyx * vec3(0.1031,0.11369,0.13787));
 p += dot(p, p.yzx+19.19);
 return fract((p.x+p.y)*p.z);
}
float eddy(vec2 p) {
 vec2 base = floor(p);
 vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
 return mix(mix(grain(base),grain(base+vec2(1.0,0.0)),f.x),
            mix(grain(base+vec2(0.0,1.0)),grain(base+vec2(1.0)),f.x),f.y);
}
vec3 shade(vec3 p) {
 if (!falling) {
  float foam = pow(0.5+0.5*sin(p.x*0.7+p.z*1.4+sin(p.x*0.2)),12.0);
  float sheen = 0.5+0.5*sin(p.y*1.6+p.x*0.25);
  return mix(vec3(0.065,0.23,0.24),vec3(0.63,0.81,0.76),foam*0.34+sheen*0.24);
 }
 vec2 column = vec2(dot(p.xz,vec2(0.45,0.63)),p.y*0.075);
 float body = eddy(column*0.6);
 column.x += body*0.9;
 float detail = 1.0 - smoothstep(0.21,0.95,fwidth(column.x));
 float foam = mix(0.2,smoothstep(0.58,0.86,eddy(column*vec2(2.1,1.3))),detail);
 return mix(deep, broken, 0.13+body*0.46+foam*0.41);
}
#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
 // One sample carried along the flow. A two-phase cross-fade (the usual flow-map trick) was tried
 // and drew still water: with a smooth pattern the two faded copies overlap, and the blend's
 // centre stays put while each copy slides.
 ALBEDO = shade(at - flow * TIME * water_flow_scale);
 if (falling) {
  EMISSION = ALBEDO * vec3(0.48, 0.60, 0.65) * (0.12 + ALBEDO.g);
 }
 ROUGHNESS = 0.27;
 METALLIC = 0.12;
}
