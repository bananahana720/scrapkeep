shader_type spatial;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	// The two strip bulbs are built into the rack. Only the bench and its contents catch their light.
	vec3 to_bulb = vec3(max(abs(abs(local.x) - 2.64) - 1.68, 0.0), local.y - 5.49, local.z - 1.29);
	float d2 = dot(to_bulb, to_bulb);
	vec3 warm = vec3(1.0, 0.68, 0.35);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.71;
	METALLIC = 0.17;
	EMISSION = warm * COLOR.rgb * (0.07 + 2.2 / (1.9 + d2));
	EMISSION += warm * (1.0 - smoothstep(0.05, 0.085, d2)) * 1.8;
}
