// 1인칭 팔(장갑, 소매)의 재질(tools/asset_pipeline/build_arms.py, make_arm_detail.py).
// skin은 색이다: 장갑은 그대로 쓰고, 소매는 회색 명암만 있어 얼룩무늬를 곱한다. relief는 노멀(R·G)과 거칠기(B).
// 가까이서 보이는 올과 가죽 결은 detail 한 장(6 cm)을 되풀이한다(R 능직, G 가죽, B 얼룩무늬의 높이).
// COLOR.r 가림(자세마다 다르다), COLOR.g 부위(0 소매, 0.2 끝단, 0.4 장갑, 0.6 조임끈), COLOR.b 얼룩무늬의 자리.

#include "res://game/world/shaders/world_light.gdshaderinc"
#include "res://game/world/shaders/held.gdshaderinc"

uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
// 얼룩무늬의 색(sRGB): 아군 병사의 군복(tools/asset_pipeline/soldier_paint.py의 MULTICAM)과 같은 모래색과 풀색 바탕,
// 풀색 얼룩, 갈색 얼룩, 짙은 갈색과 밝은 모래색의 잔가지.
uniform vec3 cloth : source_color = vec3(0.455, 0.400, 0.305);
uniform vec3 cloth_olive : source_color = vec3(0.356, 0.344, 0.262);
uniform vec3 cloth_green : source_color = vec3(0.272, 0.276, 0.206);
uniform vec3 cloth_brown : source_color = vec3(0.325, 0.255, 0.190);
uniform vec3 cloth_dark : source_color = vec3(0.205, 0.165, 0.130);
uniform vec3 cloth_light : source_color = vec3(0.545, 0.500, 0.400);
// UV 1이 겉면의 몇 m인지: 소매(길이, 둘레)와 장갑.
const vec2 SLEEVE_METERS = vec2(0.594, 0.824);
const float GLOVE_METERS = 0.40;
// 소매 한 바퀴가 UV에서 차지하는 폭과, 박음질한 솔기의 자리(build_arms.py의 sleeve_sheet).
const float SLEEVE_TURN = 0.3470;
const float SLEEVE_SEAM = 0.2494;

varying vec3 baked;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	baked = COLOR.rgb;
	Z_CLIP_SCALE = HELD_DEPTH;
}

// 높이가 0을 넘는 곳이 1. 경계는 화면의 화소 하나 폭이다.
float edge_of(float height) {
	float width = max(fwidth(height), 0.004);
	return smoothstep(-width, width, height);
}

// 얼룩무늬: 같은 높이 그림을 다섯 번 어긋나게 읽어 겹친다. 바탕의 두 색은 서로 번지고, 잔가지는 팔을 가로질러 또렷하다.
vec3 camouflage(vec2 at, float shift) {
	float base = texture(detail, at / 0.36 + vec2(shift, shift * 0.7)).b;
	float green = texture(detail, at.yx / 0.25 + vec2(shift * 1.7, 0.37)).b;
	float brown = texture(detail, at / 0.21 + vec2(0.61, shift * 2.3)).b;
	vec2 across = at * vec2(1.0 / 0.085, 1.0 / 0.21);
	float dark = texture(detail, across + vec2(shift * 3.1, 0.13)).b;
	float light = texture(detail, across.yx * vec2(0.9, 1.05) + vec2(0.29, shift * 1.3)).b;
	vec3 color = mix(cloth, cloth_olive, smoothstep(0.34, 0.66, base));
	color = mix(color, cloth_green, 0.92 * smoothstep(0.62, 0.68, green));
	color = mix(color, cloth_brown, 0.92 * smoothstep(0.70, 0.76, brown));
	color = mix(color, cloth_light, edge_of(light - 0.86));
	return mix(color, cloth_dark, edge_of(dark - 0.87));
}

void fragment() {
	bool sleeve = baked.g < 0.3;
	vec3 painted = texture(skin, UV).rgb;
	vec3 bump = texture(relief, UV).rgb;
	vec2 at = UV * (sleeve ? SLEEVE_METERS : vec2(GLOVE_METERS));
	vec3 marks = texture(detail, at / (sleeve ? 0.06 : 0.034)).rgb;
	float grain = sleeve ? marks.r : marks.g;
	vec3 color = painted;
	if (sleeve) {
		// 천은 둥글게 이어지지 않으므로 무늬가 어딘가에서 끊긴다. 끊기는 자리를 소매 밑의 박음질에 맞춘다.
		float turn = fract((UV.y - SLEEVE_SEAM) / SLEEVE_TURN) * SLEEVE_TURN;
		color *= camouflage(vec2(at.x, turn * SLEEVE_METERS.y), baked.b) * 1.25 * (0.74 + 0.42 * grain);
	} else {
		color *= 0.82 + 0.32 * grain;
	}
	float rough = bump.b + (0.5 - grain) * 0.16;
#ifndef LOW_GRAPHICS
	vec2 tilt = bump.rg * 2.0 - 1.0;
	NORMAL = normalize(TANGENT * tilt.x + BINORMAL * tilt.y
		+ NORMAL * sqrt(max(1.0 - dot(tilt, tilt), 0.04)));
	// 잔무늬의 높이는 화면 미분으로 기울기를 낸다.
	float height = grain * (sleeve ? 0.00030 : 0.00012);
	vec3 across = dFdx(VERTEX);
	vec3 along = dFdy(VERTEX);
	vec3 r1 = cross(along, NORMAL);
	vec3 r2 = cross(NORMAL, across);
	float area = dot(across, r1);
	vec3 grade = sign(area) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(abs(area) * NORMAL - grade);
#endif
	vec3 n = normalize(world_normal);
	vec3 light = held_light(world_position, n);
	// 손가락 사이와 소매 속처럼 가린 곳은 확실히 어둡다.
	float open = baked.r * baked.r;
	ALBEDO = color * mix(0.45, 1.0, open);
	ROUGHNESS = clamp(rough, 0.3, 1.0);
	SPECULAR = 0.35 * light.x * open;
	AO = light.x * open;
	sun_visible = sun_visibility(world_position, n, false) * smoothstep(0.05, 0.45, baked.r);
	EMISSION = ALBEDO * held_glow(light.y, world_position, n, NORMAL, sun_visible) * open;
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
