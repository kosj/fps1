// 총과 1인칭 팔의 재질. 구운 텍스처(색, 노멀, AO·거칠기·금속)에 모델 좌표로 읽는 잔 알갱이를 더해,
// 정조준처럼 텍스처가 서너 배로 늘어나는 거리에서도 표면이 흐려 보이지 않게 한다.
// 금속이 아닌 부분(손잡이, 총열 덮개)은 총마다 다른 색(polymer)으로 물들인다.
// 켜는 것: LOW_GRAPHICS, THIRD_PERSON(다른 병사가 든 총: 알갱이를 읽지 않는다).

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D grunge : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.42);
uniform vec3 polymer : source_color = vec3(0.42);
// 잔 알갱이의 1m당 반복 수와 세기.
uniform float grain_scale = 7.0;
uniform float grain = 1.0;

varying vec3 model_position;
varying vec3 model_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	model_position = VERTEX;
	model_normal = NORMAL;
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
		vec3 orm = texture(orm_map, UV).rgb;
		vec3 color = texture(albedo_map, UV).rgb * mix(polymer, tint, orm.b);
		float rough = orm.g;
#if !defined(LOW_GRAPHICS) && !defined(THIRD_PERSON)
		vec3 share = abs(model_normal);
		vec2 at = share.y > share.x && share.y > share.z ? model_position.xz
			: (share.x > share.z ? model_position.zy : model_position.xy);
		vec3 speck = texture(grunge, at * grain_scale).rgb;
		vec3 broad = texture(grunge, at * grain_scale * 0.21).rgb;
		// 플라스틱은 오톨도톨하게, 쇠는 결을 따라 옅게.
		float rougher = mix(0.24, 0.14, orm.b) * grain;
		color *= 1.0 + (speck.g - 0.5) * rougher + (broad.r - 0.5) * 0.09 * grain;
		rough += (speck.g - 0.5) * 0.18 * grain + (broad.g - 0.5) * 0.10 * grain;
#endif
#ifndef LOW_GRAPHICS
		NORMAL_MAP = texture(normal_map, UV).rgb;
#endif
#ifdef THIRD_PERSON
		vec3 light = baked_light(world_position, n);
#else
		vec3 light = held_light(world_position, n);
#endif
		ROUGHNESS = clamp(rough, 0.32, 1.0);
		// 쇠를 온전한 금속으로 두면 하늘색을 그대로 비춰 윗면이 남색이 된다. 조금만 금속으로 다루고,
		// 위를 보는 면은 따뜻한 쪽으로 물들여 파란 하늘빛을 지운다.
		color *= mix(vec3(1.0), vec3(1.16, 1.0, 0.78), max(n.y, 0.0));
		METALLIC = orm.b * 0.28 * light.x;
		SPECULAR = 0.3 * light.x;
		ALBEDO = color;
		AO = orm.r * light.x;
		EMISSION = color * bounced(light.y, world_position, n) * orm.r;
		sun_visible = sun_visibility(world_position, n, false);
	}
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
