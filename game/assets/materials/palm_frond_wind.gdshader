shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 frond_color : source_color = vec4(0.22, 0.48, 0.14, 1.0);
uniform vec4 backlight_color : source_color = vec4(0.38, 0.58, 0.20, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.58;

// Shared Wind Parameters (matches palm_trunk_wind.gdshader & backwater.gdshader)
uniform vec2 wind_direction = vec2(0.85, -0.52);
uniform float wind_strength : hint_range(0.0, 3.0) = 1.25;
uniform float wind_speed : hint_range(0.0, 5.0) = 1.85;
uniform float trunk_bend_amount : hint_range(0.0, 2.0) = 0.72;
uniform float frond_flutter_amount : hint_range(0.0, 1.5) = 0.48;

void vertex() {
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = dot(world_origin.xz, normalize(wind_direction)) * 0.14 + (world_origin.x * 0.07 - world_origin.z * 0.09);

	// 1. Match the trunk bend at the crown so the fronds stay attached to the swaying trunk top
	float h_norm = clamp(VERTEX.y / 9.2, 0.0, 1.3);
	float bend_factor = pow(h_norm, 2.05);

	vec3 world_wind = normalize(vec3(wind_direction.x, 0.0, wind_direction.y));
	mat3 world_to_local = transpose(mat3(
		normalize(MODEL_MATRIX[0].xyz),
		normalize(MODEL_MATRIX[1].xyz),
		normalize(MODEL_MATRIX[2].xyz)
	));
	vec3 local_wind = world_to_local * world_wind;

	float t = TIME * wind_speed;
	float gust = 0.65 + 0.35 * sin(t - phase) + 0.18 * sin(t * 2.15 - phase * 1.4);
	vec3 trunk_disp = local_wind * (bend_factor * trunk_bend_amount * wind_strength * gust);
	trunk_disp.y -= length(trunk_disp.xz) * 0.14 * h_norm;

	// 2. Frond-specific wind bend + high-frequency leaflet flutter based on radial distance from the crown center (1.55, 9.2, 0)
	vec3 crown_center = vec3(1.55, 9.2, 0.0);
	vec3 frond_offset = VERTEX - crown_center;
	float dist_from_crown = clamp(length(frond_offset.xz) / 3.6, 0.0, 1.2);
	float tip_factor = pow(dist_from_crown, 1.45);

	// Fronds get pushed further downwind + whip up and down in the breeze
	float frond_phase = phase + dot(frond_offset.xz, vec2(1.7, 2.3));
	float whip = sin(t * 3.4 - frond_phase) * 0.55 + sin(t * 6.8 - frond_phase * 1.7) * 0.45;
	float leaflet_ripple = sin(t * 11.5 + VERTEX.x * 5.5 + VERTEX.z * 5.5 - phase) * 0.14;

	vec3 frond_disp = local_wind * (tip_factor * frond_flutter_amount * wind_strength * (0.6 + 0.5 * whip));
	frond_disp.y += (whip * 0.32 + leaflet_ripple) * tip_factor * frond_flutter_amount * wind_strength;

	VERTEX += trunk_disp + frond_disp;
}

void fragment() {
	ALBEDO = frond_color.rgb * COLOR.rgb;
	ROUGHNESS = roughness;
	BACKLIGHT = backlight_color.rgb;
}
