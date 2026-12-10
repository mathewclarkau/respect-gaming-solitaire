shader_type canvas_item;
uniform float phase = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float band = 1.0 - smoothstep(0.0, 0.10, abs(UV.x - phase));
	COLOR = vec4(c.rgb + vec3(0.6, 0.55, 0.35) * band * c.a, c.a);
}
