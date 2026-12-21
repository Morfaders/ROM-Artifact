shader_type canvas_item;
render_mode blend_add;

// Lueur lente : flux gaussien aller-retour le long de la barre (esprit system_frame_glow).
// Compatible gl_compatibility (GLSL ES 3.00) — pas de return dans fragment().

uniform vec4 tint_color : source_color = vec4(0.29, 0.557, 0.769, 1.0);
uniform float glow_strength : hint_range(0.0, 2.0) = 0.58;
uniform float pulse_speed : hint_range(0.0, 4.0) = 1.15;
uniform float crest_width : hint_range(0.05, 0.5) = 0.25;
uniform float phase_offset = 0.0;
uniform float freq_mult = 1.0;

const float PI_R = 3.14159265;

void fragment() {
	float fm = max(freq_mult, 0.01);
	float pos1 = 0.5 + 0.5 * sin(TIME * 0.5 * fm + phase_offset);
	float pos2 = 0.5 + 0.5 * sin(TIME * 0.5 * PI_R * fm + 1.7 + phase_offset);

	float sigma = max(crest_width * 0.5, 0.04);
	float d1 = UV.x - pos1;
	float d2 = UV.x - pos2;
	float crest1 = exp(-(d1 * d1) / (2.0 * sigma * sigma));
	float crest2 = exp(-(d2 * d2) / (2.0 * sigma * sigma)) * 0.42;

	// Halo vertical ~2x plus serré (collé à l'axe fin).
	float mid = 1.0 - smoothstep(0.0, 0.24, abs(UV.y - 0.5));
	float edge = smoothstep(0.0, 0.05, UV.x) * (1.0 - smoothstep(0.95, 1.0, UV.x));
	float pulse = 0.86 + 0.14 * sin(TIME * pulse_speed * fm + phase_offset);

	float a = clamp((crest1 + crest2) * mid * edge * glow_strength * pulse * 0.52, 0.0, 1.0);
	vec3 rgb = tint_color.rgb;
	COLOR = vec4(rgb * a, a);
}
