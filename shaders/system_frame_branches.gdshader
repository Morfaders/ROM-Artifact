shader_type canvas_item;
render_mode blend_add;

// Filaments / branches magiques dores ondulant autour du rectangle SystemFrame.
// Compatible gl_compatibility (GLSL ES 3.00).

uniform vec2 rect_size = vec2(400.0, 560.0);
uniform vec4 pad = vec4(28.0, 24.0, 28.0, 28.0); // L, T, R, B
uniform float branch_strength : hint_range(0.0, 2.0) = 0.62;
uniform float wave_speed : hint_range(0.0, 4.0) = 1.15;
uniform float boost : hint_range(0.0, 2.0) = 0.0;

const float PI_R = 3.14159265;
const float PHI_R = 1.618034;

float hash11(float n) {
	return fract(sin(n) * 43758.5453123);
}

// Distance signee au bord du rectangle [0,w]x[0,h] : 0 sur le bord, >0 dehors, <0 dedans.
float sd_rect_border(vec2 p, float w, float h) {
	vec2 half_sz = vec2(w, h) * 0.5;
	vec2 q = abs(p - half_sz) - half_sz;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
}

// Abscisse curviligne continue le long du perimetre (pixels), sens horaire depuis coin HG.
float perimeter_s(vec2 p, float w, float h) {
	float peri = 2.0 * (w + h);
	float s = 0.0;
	if (p.y <= 0.0 && p.x >= 0.0 && p.x <= w) {
		s = p.x;
	} else if (p.x >= w && p.y >= 0.0 && p.y <= h) {
		s = w + p.y;
	} else if (p.y >= h && p.x >= 0.0 && p.x <= w) {
		s = w + h + (w - p.x);
	} else if (p.x <= 0.0 && p.y >= 0.0 && p.y <= h) {
		s = 2.0 * w + h + (h - p.y);
	} else if (p.x <= 0.0 && p.y <= 0.0) {
		s = 0.0;
	} else if (p.x >= w && p.y <= 0.0) {
		s = w;
	} else if (p.x >= w && p.y >= h) {
		s = w + h;
	} else if (p.x <= 0.0 && p.y >= h) {
		s = 2.0 * w + h;
	} else {
		float dt = p.y;
		float dr = w - p.x;
		float db = h - p.y;
		float dl = p.x;
		float m = min(min(dt, dr), min(db, dl));
		if (m == dt) {
			s = p.x;
		} else if (m == dr) {
			s = w + p.y;
		} else if (m == db) {
			s = w + h + (w - p.x);
		} else {
			s = 2.0 * w + h + (h - p.y);
		}
	}
	return mod(s, peri);
}

float wrap_abs(float a, float period) {
	float x = abs(a);
	return min(x, period - x);
}

// Ruban fin ondulant a une distance d cible.
float ribbon(float s, float d, float freq, float spd, float phase, float base_d, float amp, float half_w) {
	float center_d = base_d + amp * sin(s * freq + TIME * wave_speed * spd + phase);
	float core = 1.0 - smoothstep(0.0, half_w, abs(d - center_d));
	float band = smoothstep(-0.5, 1.5, d) * (1.0 - smoothstep(18.0, 22.0, d));
	return core * band;
}

// Vrilles qui se detachent du bord, s'incurvent et s'affinent.
float tendril_layer(float s, float d, float peri, float period, float seed, float spd) {
	float cell = floor(s / period);
	float u = fract(s / period);
	float h = hash11(cell * 19.17 + seed);
	float h2 = hash11(cell * 7.91 + seed * 3.1);

	float drift = fract(TIME * wave_speed * 0.065 * spd + h);
	float cu = fract(0.28 + h * 0.42 + drift);
	float du = wrap_abs(u - cu, 1.0);
	float env = smoothstep(0.20, 0.035, du);

	float reach = mix(9.0, 19.5, h2);
	float t = clamp(d / max(reach, 0.001), 0.0, 1.0);
	float lateral = sin(t * PI_R * (1.0 + h * 0.7) + h2 * PI_R * 2.0) * mix(2.5, 6.5, h);
	float spine_u = fract(cu + lateral / period);
	float ds = wrap_abs(u - spine_u, 1.0) * period;

	float half_w = mix(2.4, 0.55, smoothstep(0.0, 1.0, t));
	half_w *= 1.0 - smoothstep(0.72, 1.0, t);
	float core = 1.0 - smoothstep(0.0, max(half_w, 0.15), ds);

	float band = smoothstep(0.0, 1.2, d) * (1.0 - smoothstep(reach * 0.82, reach, d));
	float tip = smoothstep(reach * 0.55, reach * 0.82, d) * (1.0 - smoothstep(reach * 0.82, reach, d));

	return env * band * (core * 0.85 + tip * 0.65);
}

void fragment() {
	vec2 full = rect_size + pad.xy + pad.zw;
	vec2 p = UV * full - pad.xy;
	float w = max(rect_size.x, 1.0);
	float h = max(rect_size.y, 1.0);
	float peri = 2.0 * (w + h);

	float d = sd_rect_border(p, w, h);
	float s = perimeter_s(p, w, h);

	// Masque interieur (texte net) et exterieur / bords du ColorRect.
	float inner_mask = smoothstep(-3.0, -0.5, d);
	float outer_mask = 1.0 - smoothstep(20.0, 22.0, d);
	vec2 edge_uv = min(UV, vec2(1.0) - UV);
	float edge_fade = smoothstep(0.0, 0.012, min(edge_uv.x, edge_uv.y));
	float mask = inner_mask * outer_mask * edge_fade;

	// 2 rubans — ratios irrationnels (1, π, φ).
	float r1 = ribbon(s, d, 0.045 * 1.0, 1.0, 0.0, 4.5, 2.8, 1.35);
	float r2 = ribbon(s, d, 0.045 * PI_R, PHI_R, 1.7, 9.5, 3.4, 1.15);

	// Vrilles periodiques a periodes irrationnelles.
	float t1 = tendril_layer(s, d, peri, 97.0, 2.3, 1.0);
	float t2 = tendril_layer(s, d, peri, 97.0 * PHI_R, 5.8, PI_R * 0.35);
	float t3 = tendril_layer(s, d, peri, 137.0, 11.4, 0.72);

	float field = r1 * 0.55 + r2 * 0.48 + t1 * 0.70 + t2 * 0.55 + t3 * 0.42;
	field = clamp(field, 0.0, 1.5);

	float strength = branch_strength * (1.0 + boost * 0.6);
	float a = clamp(mask * field * strength, 0.0, 1.0);

	vec3 core_col = vec3(1.0, 0.90, 0.58);
	vec3 halo_col = vec3(0.92, 0.58, 0.14);
	float core_w = clamp(field * 1.2, 0.0, 1.0);
	vec3 rgb = mix(halo_col, core_col, core_w);

	COLOR = vec4(rgb * a, a);
}
