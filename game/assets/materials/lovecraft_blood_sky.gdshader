shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.015, 0.012, 0.028);
uniform vec3 sky_horizon_color : source_color = vec3(0.16, 0.025, 0.045);
uniform vec3 ground_color : source_color = vec3(0.02, 0.008, 0.012);

uniform vec3 moon_direction = vec3(-0.35, 0.24, -0.905);
uniform vec3 moon_core_color : source_color = vec3(0.95, 0.14, 0.08);
uniform vec3 moon_halo_color : source_color = vec3(0.55, 0.03, 0.06);
uniform float moon_size : hint_range(0.01, 0.25) = 0.065;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.05;
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 m_dir = normalize(moon_direction);

	// 1. Base Eldritch Night Sky Gradient (Void indigo zenith -> crimson-violet horizon)
	float up = clamp(dir.y, 0.0, 1.0);
	float down = clamp(-dir.y, 0.0, 1.0);
	vec3 col = mix(sky_horizon_color, sky_top_color, pow(up, 0.48));
	col = mix(col, ground_color, pow(down, 0.4));

	// 2. Faint Eerie Stars in the upper night sky
	if (dir.y > 0.05) {
		vec2 star_uv = dir.xz / (dir.y + 0.25) * 95.0;
		float s = hash(floor(star_uv));
		if (s > 0.992) {
			float twinkle = 0.5 + 0.5 * sin(TIME * 2.5 + s * 100.0);
			col += vec3(0.85, 0.55, 0.60) * pow((s - 0.992) / 0.008, 2.0) * twinkle * smoothstep(0.05, 0.4, dir.y);
		}
	}

	// 3. Giant Lovecraftian Blood Moon Disc + Crater Details + Atmospheric Crimson Halo
	float cos_angle = dot(dir, m_dir);
	float angle = acos(clamp(cos_angle, -1.0, 1.0));

	// Wide atmospheric blood-red halo around the moon
	float outer_halo = exp(-angle * 4.5) * 0.75 + exp(-angle * 16.0) * 1.1;
	col += moon_halo_color * outer_halo;

	// Sharp Blood Moon disc
	if (angle < moon_size) {
		float r_frac = angle / moon_size;
		// Limb darkening + eerie crater/vein mottling across the moon face
		vec2 moon_uv = (dir.xy - m_dir.xy) / moon_size * 3.5;
		float craters = fbm(moon_uv * 2.2);
		float limb = sqrt(max(0.0, 1.0 - r_frac * r_frac));
		vec3 disc_col = mix(moon_halo_color * 1.4, moon_core_color * 2.8, limb);
		disc_col *= (0.72 + 0.38 * craters);
		// Soft anti-aliased edge
		float edge = 1.0 - smoothstep(moon_size * 0.92, moon_size, angle);
		col = mix(col, disc_col, edge);
	}

	// 4. Drifting Eldritch Storm Clouds silhouetted & rim-lit by the Blood Moon
	if (dir.y > -0.05) {
		vec2 cloud_uv = dir.xz / (max(0.08, dir.y + 0.12)) * 0.65 + vec2(TIME * 0.012, -TIME * 0.008);
		float c_noise = fbm(cloud_uv);
		float cloud_mask = smoothstep(0.45, 0.78, c_noise) * smoothstep(-0.02, 0.25, dir.y);
		// Clouds near the moon catch a sinister crimson under-glow; distant clouds are dark abyssal silhouettes
		vec3 cloud_col = mix(vec3(0.01, 0.005, 0.015), moon_core_color * 0.55, exp(-angle * 3.2));
		col = mix(col, cloud_col, cloud_mask * 0.78);
	}

	COLOR = col;
}
