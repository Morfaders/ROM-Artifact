shader_type canvas_item;
render_mode blend_mix;

// Barre d'aggro : tube, reflet, flux plasma, filaments.
// Compatible gl_compatibility (GLSL ES 3.00) — pas de return dans fragment().

uniform vec4 tint_color : source_color = vec4(0.55, 0.42, 0.78, 1.0);
uniform float phase_offset = 0.0;
uniform float freq_mult = 1.0;
uniform vec2 rect_size = vec2(64.0, 15.0);
uniform float highlight : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D beam_tex : hint_default_transparent, filter_linear, repeat_disable;

const float PI_R = 3.14159265;
const float PHI_R = 1.618034;

void fragment() {
	vec2 sz = max(rect_size, vec2(1.0));
	float fm = max(freq_mult, 0.01);
	float h = clamp(highlight, 0.0, 1.0);
	vec3 tint = tint_color.rgb;

	// Tube : bords plus sombres et plus saturés, cœur éclairci vers le blanc.
	float edge = abs(UV.y - 0.5) * 2.0;
	float tube = smoothstep(0.08, 1.0, edge);
	float luma = dot(tint, vec3(0.299, 0.587, 0.114));
	vec3 saturated = clamp(mix(vec3(luma), tint, 1.28), 0.0, 1.0);
	vec3 dark = saturated * 0.55;
	vec3 core = mix(tint, vec3(1.0), 0.35);
	vec3 col = mix(core, dark, tube);

	// Reflet spéculaire sur le tiers supérieur.
	float spec_d = (UV.y - 0.30) / 0.065;
	float spec = exp(-(spec_d * spec_d));
	col = mix(col, vec3(1.0, 0.98, 0.93), spec * 0.20);

	// Flux plasmatique lent, ±22 % de luminosité, bandes déphasées par segment.
	float w1 = sin(UV.x * (7.5 * fm) - TIME * (0.46 * fm) + phase_offset);
	float w2 = sin(UV.x * (13.0 * fm) - TIME * (0.29 * fm) + phase_offset * PHI_R + 1.7);
	float w3 = sin(UV.x * (4.6 * fm) + TIME * (0.17 * fm) + phase_offset * 0.41 + 0.6);
	float flow = w1 * 0.55 + w2 * 0.30 + w3 * 0.15;
	col *= 1.0 + flow * 0.22;
	col += vec3(0.09, 0.08, 0.06) * clamp(flow, 0.0, 1.0);

	// 3 rubans ondulants, amplitude en pixels, contenus dans la barre.
	float mid_y = sz.y * 0.5;
	float dy = UV.y * sz.y - mid_y;
	float nx = UV.x;
	float amp = min(sz.y * 0.22, 2.8);
	float c1 = amp * 0.45 * sin(nx * 7.6 * fm + TIME * 0.80 * fm + phase_offset);
	float c2 = amp * 0.75 * sin(nx * 6.3 * PI_R * fm + TIME * 0.58 * fm + phase_offset + 2.1);
	float c3 = amp * 0.35 * sin(nx * 4.4 * PHI_R * fm - TIME * 0.44 * fm + phase_offset + 4.0);
	float r1 = (1.0 - smoothstep(0.05, 0.85, abs(dy - c1))) * 0.70;
	float r2 = (1.0 - smoothstep(0.05, 0.75, abs(dy - c2))) * 0.55;
	float r3 = (1.0 - smoothstep(0.05, 0.70, abs(dy - c3))) * 0.40;
	float ribbons = clamp(r1 + r2 + r3, 0.0, 1.0);
	float vmask = smoothstep(0.0, 0.10, UV.y) * (1.0 - smoothstep(0.90, 1.0, UV.y));
	ribbons *= vmask;
	vec3 filament = mix(tint, vec3(1.0, 0.96, 0.88), 0.75);
	col += filament * ribbons * 0.40;

	// Cœur du faisceau (texture) : seulement le filament le plus chaud, sans les embouts.
	float beam_u = mix(0.22, 0.78, fract(UV.x * 1.7 - TIME * 0.035 * fm + phase_offset * 0.02));
	float beam_a = texture(beam_tex, vec2(beam_u, clamp(UV.y, 0.0, 1.0))).a;
	float beam_core = smoothstep(0.78, 0.98, beam_a);
	col += vec3(1.0, 0.97, 0.90) * beam_core * 0.34;

	// Vignette d'extrémité pour séparer les segments.
	float ends = smoothstep(0.0, 0.07, UV.x) * (1.0 - smoothstep(0.93, 1.0, UV.x));
	col *= mix(0.58, 1.0, ends);

	col = mix(col, vec3(1.0), 0.28 * h);
	col *= 1.0 + 0.08 * h;
	col = clamp(col, 0.0, 1.0);

	COLOR = vec4(col * COLOR.rgb, 0.98 * COLOR.a);
}
