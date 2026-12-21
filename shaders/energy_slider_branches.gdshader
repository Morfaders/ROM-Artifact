shader_type canvas_item;
render_mode blend_add;

// Rubans / filaments fins ondulant de part et d'autre de la barre (esprit system_frame_branches).
// Compatible gl_compatibility (GLSL ES 3.00) — pas de return dans fragment().

uniform vec2 rect_size = vec2(200.0, 40.0);
uniform vec4 tint_color : source_color = vec4(0.29, 0.557, 0.769, 1.0);
uniform float branch_strength : hint_range(0.0, 2.0) = 0.58;
uniform float wave_speed : hint_range(0.0, 4.0) = 1.05;
uniform float phase_offset = 0.0;
uniform float freq_mult = 1.0;

const float PI_R = 3.14159265;
const float PHI_R = 1.618034;

void fragment() {
	vec2 sz = max(rect_size, vec2(1.0));
	vec2 p = UV * sz;
	float mid_y = sz.y * 0.5;
	float nx = UV.x;
	float dy = p.y - mid_y;
	float fm = max(freq_mult, 0.01);

	float end_fade = smoothstep(0.0, 0.055, UV.x) * (1.0 - smoothstep(0.945, 1.0, UV.x));

	// 3 rubans — amplitude ~2–3 px, fréquences irrationnelles + désync par barre.
	float c1 = 2.1 + 2.5 * sin(nx * 7.8 * fm + TIME * wave_speed + phase_offset);
	float c2 = -2.4 + 2.75 * sin(nx * 7.8 * PI_R * fm + TIME * wave_speed * PHI_R + 1.3 + phase_offset);
	float c3 = 3.1 + 2.0 * sin(nx * 5.2 * PHI_R * fm + TIME * wave_speed * 0.72 + 2.5 + phase_offset);

	float r1 = (1.0 - smoothstep(0.0, 0.8, abs(dy - c1))) * 0.58;
	float r2 = (1.0 - smoothstep(0.0, 0.75, abs(dy - c2))) * 0.50;
	float r3 = (1.0 - smoothstep(0.0, 0.7, abs(dy - c3))) * 0.34;

	float field = clamp(r1 + r2 + r3, 0.0, 1.5);
	float pulse = 0.88 + 0.12 * sin(TIME * 1.08 * fm + phase_offset);
	float a = clamp(field * end_fade * branch_strength * pulse, 0.0, 1.0);

	vec3 halo = tint_color.rgb * 0.88;
	vec3 core = mix(tint_color.rgb, vec3(1.0, 0.97, 0.90), 0.42);
	vec3 rgb = mix(halo, core, clamp(field * 1.1, 0.0, 1.0));
	COLOR = vec4(rgb * a, a);
}
