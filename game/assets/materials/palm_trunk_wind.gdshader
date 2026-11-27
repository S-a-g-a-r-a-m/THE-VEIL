shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D bark_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 bark_tint : source_color = vec4(1.0, 0.96, 0.92, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.88;
uniform float triplanar_scale : hint_range(0.05, 5.0) = 0.85;

// Shared Wind Parameters (matches backwater.gdshader)
uniform vec2 wind_direction = vec2(0.85, -0.52);
uniform float wind_strength : hint_range(0.0, 3.0) = 1.25;
uniform float wind_speed : hint_range(0.0, 5.0) = 1.85;
uniform float trunk_bend_amount : hint_range(0.0, 2.0) = 0.72;

varying vec3 local_pos;
varying vec3 local_nrm;

void vertex() {
	local_pos = VERTEX;
	local_nrm = NORMAL;

	// World-space origin of this palm instance for natural phase variation across the grove
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = dot(world_origin.xz, normalize(wind_direction)) * 0.14 + (world_origin.x * 0.07 - world_origin.z * 0.09);

	// Normalized height along the 9.2m trunk (0 at root -> 1 at crown)
	float h_norm = clamp(VERTEX.y / 9.2, 0.0, 1.3);
	float bend_factor = pow(h_norm, 2.05);

	// Convert world wind direction into this tree instance's local space so all trees bend in the same world wind direction!
	vec3 world_wind = normalize(vec3(wind_direction.x, 0.0, wind_direction.y));
	mat3 world_to_local = transpose(mat3(
		normalize(MODEL_MATRIX[0].xyz),
		normalize(MODEL_MATRIX[1].xyz),
		normalize(MODEL_MATRIX[2].xyz)
	));
	vec3 local_wind = world_to_local * world_wind;

	float t = TIME * wind_speed;
	// Steady wind lean + rhythmic gusts
	float gust = 0.65 + 0.35 * sin(t - phase) + 0.18 * sin(t * 2.15 - phase * 1.4);
	vec3 disp = local_wind * (bend_factor * trunk_bend_amount * wind_strength * gust);
	// Slight vertical dip when bending far
	disp.y -= length(disp.xz) * 0.14 * h_norm;

	VERTEX += disp;
}

void fragment() {
	// Seamless triplanar bark mapping in local space
	vec3 bf = normalize(abs(local_nrm));
	bf /= (bf.x + bf.y + bf.z + 0.0001);
	vec3 p = local_pos * triplanar_scale;

	vec4 tx = texture(bark_texture, p.zy);
	vec4 ty = texture(bark_texture, p.xz);
	vec4 tz = texture(bark_texture, p.xy);
	vec4 bark = tx * bf.x + ty * bf.y + tz * bf.z;

	ALBEDO = bark.rgb * bark_tint.rgb * COLOR.rgb;
	ROUGHNESS = roughness;
}
