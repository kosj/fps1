// 1인칭 팔(장갑, 소매)의 재질. 색 텍스처 없이, 정점에 구워 둔 자료와 잔무늬 한 장으로 칠한다
// (tools/asset_pipeline/build_arms.py, make_arm_detail.py).
// COLOR.r 가림, COLOR.g 부위(0 소매, 0.2 끝단, 0.4 장갑, 0.6 덧댐, 0.8 보호대, 1 수류탄), COLOR.b 골의 깊이,
// UV 겉면을 따라 잰 거리(m). 잔무늬 한 장이 6 cm다.

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 cloth : source_color = vec3(0.30, 0.285, 0.235);
uniform vec3 cloth_dark : source_color = vec3(0.215, 0.215, 0.18);
uniform vec3 cloth_light : source_color = vec3(0.365, 0.34, 0.27);

varying vec3 baked;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	baked = COLOR.rgb;
}

void fragment() {
	vec3 n = normalize(world_normal);
	float region = baked.g * 5.0;
	bool woven = region < 1.5;
	float fold = baked.b;
	vec3 marks = texture(detail, UV / (woven ? 0.06 : 0.034)).rgb;
	float relief = woven ? marks.r : marks.g;
	vec3 color;
	float rough;
	float depth = 0.0004;
	if (region < 0.5) {
		float camo = texture(detail, UV / 0.21).b;
		color = mix(mix(cloth_dark, cloth, smoothstep(0.1, 0.4, camo)), cloth_light,
			smoothstep(0.6, 0.9, camo));
		rough = 0.94;
	} else if (region < 1.5) {
		color = cloth_dark * 1.08;
		rough = 0.94;
	} else if (region < 2.5) {
		color = vec3(0.185, 0.185, 0.19);
		rough = 0.68;
		depth = 0.00016;
	} else if (region < 3.5) {
		color = vec3(0.30, 0.275, 0.235);
		rough = 0.82;
		depth = 0.0002;
	} else if (region < 4.5) {
		color = vec3(0.115, 0.115, 0.12);
		rough = 0.55;
		depth = 0.0001;
	} else {
		color = vec3(0.25, 0.29, 0.21);
		rough = 0.6;
		depth = 0.0001;
	}
	color *= woven ? 0.80 + 0.36 * relief : 0.90 + 0.17 * relief;
	color *= 1.0 - 0.55 * fold;
	rough += (0.5 - relief) * 0.12;
#ifndef LOW_GRAPHICS
	// 잔무늬의 높이를 화면 미분으로 기울기로 바꾼다(접선 자료 없이도 결이 빛을 받는다).
	float height = (relief - fold * 1.5) * depth;
	vec3 across = dFdx(VERTEX);
	vec3 along = dFdy(VERTEX);
	vec3 r1 = cross(along, NORMAL);
	vec3 r2 = cross(NORMAL, across);
	float area = dot(across, r1);
	vec3 grade = sign(area) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(abs(area) * NORMAL - grade);
#endif
	vec3 light = held_light(world_position, n);
	ALBEDO = color;
	ROUGHNESS = clamp(rough, 0.3, 1.0);
	SPECULAR = 0.3 * light.x * baked.r;
	AO = light.x * baked.r;
	sun_visible = sun_visibility(world_position, n, false) * smoothstep(0.05, 0.45, baked.r);
	EMISSION = color * held_glow(light.y, world_position, n, NORMAL, sun_visible) * baked.r;
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
