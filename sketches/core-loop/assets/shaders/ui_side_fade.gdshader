shader_type canvas_item;

// Lets a picture end softly at its left and right side, where something in it is longer than the picture is wide.
uniform float share : hint_range(0.0, 0.5) = 0.1;


void fragment() {
	COLOR.a *= smoothstep(0.0, share, UV.x) * smoothstep(0.0, share, 1.0 - UV.x);
}
