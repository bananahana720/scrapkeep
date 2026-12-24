// The ring at a cable's start (zip_shackle_ring.glb) as its shaders see it: its middle at the origin, its axis along z,
// wood from 3.5 to 4.2 m out and 0.4 m to either side.

// Two painted bars on each cheek, left and right: here the hook takes hold.
float hoop_mark(vec3 at) {
	float out_m = length(at.xy);
	float along = abs(asin(clamp(at.y / max(out_m, 0.001), -1.0, 1.0))) * out_m;
	float bar = smoothstep(0.05, 0.07, along) * (1.0 - smoothstep(0.23, 0.25, along));
	float cheek = smoothstep(3.62, 3.65, out_m) * (1.0 - smoothstep(4.05, 4.08, out_m));
	return bar * cheek * step(0.38, abs(at.z));
}
