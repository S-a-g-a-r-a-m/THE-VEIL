shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.18, 0.38, 0.28, 0.88);
uniform vec4 deep_color : source_color = vec4(0.07, 0.19, 0.14, 0.98);
uniform vec4 foam_color : source_color = vec4(0.78, 0.85, 0.78, 0.65);

uniform float depth_fade_distance : hint_range(0.5, 25.0) = 9.5;
uniform float shore_foam_width : hint_range(0.05, 2.0) = 0.55;
uniform float roughness : hint_range(0.0, 1.0) = 0.05;
uniform float metallic : hint_range(0.0, 1.0) = 0.28;

// Wind & Vibration Parameters (shared direction with trees: +X, -Z breeze down the canal)
uniform vec2 wind_direction = vec2(0.85, -0.52);
uniform float wind_strength : hint_range(0.0, 3.0) = 1.25;
uniform float wave_speed : hint_range(0.0, 3.0) = 0.85;
uniform float wave_height : hint_range(0.0, 0.5) = 0.075;
uniform float wind_vibration_strength : hint_range(0.0, 1.5) = 0.65;
uniform float normal_strength : hint_range(0.0, 2.5) = 0.95;

uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;

// Blood Moon reflection (must match moon_direction in lovecraft_blood_sky.gdshader)
uniform vec3 moon_direction = vec3(-0.35, 0.24, -0.905);
uniform vec3 moon_reflection_color : source_color = vec3(1.0, 0.12, 0.06);
uniform float moon_reflection_strength : hint_range(0.0, 20.0) = 7.5;
uniform float moon_glitter_sharpness : hint_range(8.0, 2048.0) = 380.0;
uniform float moon_path_width : hint_range(0.0, 1.0) = 0.35;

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
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = rot * p * 2.04;
		a *= 0.5;
	}
	return v;
}

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 w_dir = normalize(wind_direction);
	vec2 w_perp = vec2(-w_dir.y, w_dir.x);
	float t = TIME * wave_speed * wind_strength;

	// Primary wind-driven swell traveling along wind_direction
	float along = dot(world_pos.xz, w_dir);
	float across = dot(world_pos.xz, w_perp);

	float swell1 = sin(along * 0.42 - t * 2.4) * cos(across * 0.25 + t * 0.9);
	float swell2 = sin(along * 0.85 - t * 3.6 + across * 0.35) * 0.55;
	// High-frequency wind gust vibration
	float micro_vib = sin(along * 2.6 - t * 7.5) * cos(across * 1.8 - t * 5.2) * 0.22 * wind_vibration_strength;

	VERTEX.y += (swell1 + swell2 + micro_vib) * wave_height * wind_strength;
}

void fragment() {
	vec2 w_dir = normalize(wind_direction);
	float t = TIME * wave_speed * wind_strength;

	// Macro wind wave UVs + high-frequency wind-shimmer capillary ripples
	vec2 uv_swell = world_pos.xz * 0.38 - w_dir * (t * 0.75);
	vec2 uv_cross = world_pos.xz * 0.72 - vec2(w_dir.x * 0.6, -w_dir.y * 0.8) * (t * 0.95);
	vec2 uv_vibrate = world_pos.xz * 2.85 - w_dir * (t * 3.4);

	float eps = 0.06;
	float h_c = fbm(uv_swell) + fbm(uv_cross) * 0.55 + noise(uv_vibrate) * 0.28 * wind_vibration_strength;
	float h_x = fbm(uv_swell + vec2(eps, 0.0)) + fbm(uv_cross + vec2(eps, 0.0)) * 0.55 + noise(uv_vibrate + vec2(eps * 3.0, 0.0)) * 0.28 * wind_vibration_strength;
	float h_z = fbm(uv_swell + vec2(0.0, eps)) + fbm(uv_cross + vec2(0.0, eps)) * 0.55 + noise(uv_vibrate + vec2(0.0, eps * 3.0)) * 0.28 * wind_vibration_strength;

	vec3 ripple_normal = normalize(vec3(
		(h_c - h_x) * normal_strength * wind_strength,
		1.0,
		(h_c - h_z) * normal_strength * wind_strength
	));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(ripple_normal, 0.0)).xyz, 0.75));

	// Depth fade against riverbed / canal banks
	float depth_raw = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth_raw);
	vec4 view_depth = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_depth.xyz /= view_depth.w;
	float water_depth = max(0.0, VERTEX.z - view_depth.z);

	float depth_blend = clamp(water_depth / depth_fade_distance, 0.0, 1.0);
	vec4 water_col = mix(shallow_color, deep_color, depth_blend);

	// Wind-pushed shoreline foam
	float shore_mask = 1.0 - smoothstep(0.0, shore_foam_width, water_depth);
	float foam_ripple = step(0.42, shore_mask + (h_c - 0.5) * 0.35 * shore_mask);
	vec3 final_rgb = mix(water_col.rgb, foam_color.rgb, foam_ripple * foam_color.a * shore_mask);

	// Blood Moon reflection & crimson shimmer path across the rippling water
	vec3 view_world = normalize(CAMERA_POSITION_WORLD - world_pos);
	vec3 m_dir = normalize(moon_direction);
	vec3 world_nrm = normalize(mix(vec3(0.0, 1.0, 0.0), ripple_normal, 0.75));
	vec3 refl_dir = reflect(-view_world, world_nrm);
	float moon_dot = max(0.0, dot(refl_dir, m_dir));

	float moon_glitter = pow(moon_dot, moon_glitter_sharpness) * moon_reflection_strength;
	float moon_path = pow(moon_dot, 22.0) * moon_path_width * 1.8;
	float fresnel = pow(1.0 - max(0.0, dot(view_world, world_nrm)), 4.0);
	vec3 moon_glow = moon_reflection_color * (moon_glitter + moon_path + fresnel * 0.14);

	ALBEDO = final_rgb;
	EMISSION = moon_glow;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = 0.65;
	ALPHA = clamp(mix(0.75, water_col.a, smoothstep(0.0, 0.25, water_depth)), 0.0, 1.0);
}
