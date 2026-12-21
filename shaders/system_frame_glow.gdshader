shader_type canvas_item;
render_mode blend_add;

// Flux lumineux dore continu le long du perimetre du cadre Systeme.
// Deux flux a ratio irrationnel 1:π — jamais de motif symetrique repetitif.
// Multiplie toujours par tex.a : le centre transparent reste transparent.

uniform float flow_speed : hint_range(0.0, 1.0) = 0.025;
uniform float second_speed_ratio : hint_range(1.0, 6.0) = 3.14159265;
uniform float pulse_speed : hint_range(0.0, 4.0) = 1.2;
uniform float glow_strength : hint_range(0.0, 2.0) = 0.55;
uniform float wave_width : hint_range(0.01, 0.3) = 0.07;
uniform vec4 gold_tint : source_color = vec4(1.0, 0.8509804, 0.4784314, 1.0); // #ffd97a
uniform float boost : hint_range(0.0, 2.0) = 0.0;

// Distance torique sur [0,1] (0 = coincidence, 0.5 = oppose).
float wrap_dist(float a, float b) {
	return abs(fract(a - b + 0.5) - 0.5);
}

// Enveloppe d'intensite organique [0.20, 1.0], plafonnee a l'intensite max actuelle.
float crest_intensity_env(float ph) {
	float n = sin(TIME * 0.53 + ph)
		+ sin(TIME * 0.53 * 1.618034 + ph * 2.3)
		+ sin(TIME * 0.53 * 2.7182818 + ph * 4.1);
	return clamp(0.60 + 0.40 * (n / 3.0), 0.20, 1.0);
}

// Abscisse curviligne sur le carre UV (vitesse visuelle reguliere).
float square_perimeter_phase(vec2 p) {
	float ax = abs(p.x);
	float ay = abs(p.y);
	float s = max(ax, ay);
	vec2 q = (s > 1e-5) ? (p / s) * 0.5 : vec2(0.5, 0.0);
	// Perimetre 4, phase [0,1], depart bord droit, sens anti-horaire.
	if (ax >= ay) {
		if (q.x >= 0.0) {
			return (q.y + 0.5) / 4.0;
		}
		return 0.5 + (0.5 - q.y) / 4.0;
	}
	if (q.y >= 0.0) {
		return 0.25 + (0.5 - q.x) / 4.0;
	}
	return 0.75 + (q.x + 0.5) / 4.0;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float mask = smoothstep(0.08, 0.35, tex.a);

	vec2 p = UV - vec2(0.5);
	float peri = square_perimeter_phase(p);

	float crest1 = smoothstep(wave_width, 0.0, wrap_dist(peri, TIME * flow_speed));
	float crest2 = smoothstep(wave_width * 0.8, 0.0, wrap_dist(peri, -TIME * flow_speed * second_speed_ratio + 0.37)) * 0.85;
	crest1 *= crest_intensity_env(0.0);
	crest2 *= crest_intensity_env(2.7);
	float crests = clamp(crest1 + crest2, 0.0, 1.0);

	float pulse = 0.5 + 0.5 * sin(TIME * pulse_speed);
	float pulse_mod = mix(0.85, 1.15, pulse);

	const float base_glow = 0.22;
	float a = mask * (base_glow + glow_strength * crests) * (1.0 + boost * 0.6) * pulse_mod;
	vec3 gold = gold_tint.rgb;
	COLOR = vec4(gold * a, a);
}
