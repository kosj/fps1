// 병사의 재질. 한 장짜리 회색 텍스처에서 밝은 천(군복, 헬멧 덮개)만 팀 색으로 물들이고, 어두운 장비(조끼,
// 배낭, 장화, 장갑)는 중립색으로 남긴다. 윤곽에는 팀 색 테두리 빛을 얹고 멀수록 세게 해서, 24 m 밖의
// 작은 병사가 비슷한 색의 벽 앞에서도 떠 보이게 한다(휴대폰에서 적은 30픽셀 남짓이다).

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D orm_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 team : source_color = vec3(0.75, 0.25, 0.2);
uniform vec3 gear : source_color = vec3(0.62, 0.58, 0.5);
uniform float rim_strength = 1.0;

varying float distance_to_eye;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	distance_to_eye = distance(world_position, CAMERA_POSITION_WORLD);
}

void fragment() {
	if (in_shadow_map(PROJECTION_MATRIX)) {
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
		sun_visible = 0.0;
		EMISSION = packed_depth(-VERTEX.z / SUN_RANGE);
	} else {
		vec3 n = normalize(world_normal);
		vec3 texel = texture(albedo_map, UV).rgb;
		// 천은 밝고(sRGB 0.52~0.58) 장비는 어둡다(0.2~0.38). 문턱 하나로 갈린다.
		float luma = dot(texel, vec3(0.3, 0.55, 0.15));
		if (!OUTPUT_IS_SRGB) {
			luma = pow(luma, 1.0 / 2.2);
		}
		float cloth = smoothstep(0.40, 0.49, luma);
		vec3 dyed = team * mix(0.34, 0.84, smoothstep(0.44, 0.61, luma));
		vec3 color = mix(texel * gear * 1.45, dyed, cloth);
		vec3 light = baked_light(world_position, n);
		float open = light.x * (0.6 + 0.4 * light.z);
#ifndef LOW_GRAPHICS
		NORMAL_MAP = texture(normal_map, UV).rgb;
		vec3 orm = texture(orm_map, UV).rgb;
		ROUGHNESS = clamp(orm.g, 0.45, 1.0);
#else
		ROUGHNESS = 0.9;
#endif
		SPECULAR = 0.3;
		ALBEDO = color;
		AO = max(open, 0.25);
		float far = smoothstep(6.0, 30.0, distance_to_eye);
		float edge = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
		float rim = pow(edge, mix(3.0, 1.7, far)) * mix(0.25, 0.8, far) * rim_strength;
		// 테두리 빛과, 멀수록 조금씩 스스로 밝아지는 몫(그늘 속의 먼 적도 윤곽을 잃지 않는다).
		EMISSION = shown(pow(color, vec3(2.2)) * (bounce_light * light.y + blast_on(world_position, n))
			+ pow(team, vec3(2.2)) * (rim * 0.8 + far * 0.10 * cloth));
		sun_visible = dot(n, sun_back) > 0.0 ? sun_visibility(world_position, n, false) : 0.0;
	}
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
