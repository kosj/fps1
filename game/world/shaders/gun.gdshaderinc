// 총과 1인칭 팔의 재질. 구운 텍스처(색, 노멀, AO·거칠기·금속)에 모델 좌표로 읽는 잔 알갱이를 더해,
// 정조준처럼 텍스처가 서너 배로 늘어나는 거리에서도 표면이 흐려 보이지 않게 한다.
// ORM의 B가 재질을 가른다: 0 폴리머(총마다 다른 색 polymer로 물들인다), 0.8쯤 알루미늄(무광), 1 쇠(매끈하다).
// 거칠기가 0인 곳은 스스로 보이는 조준점이다(tools/asset_pipeline/gun_paint.py).
// 켜는 것: LOW_GRAPHICS, THIRD_PERSON(다른 병사가 든 총: 알갱이를 읽지 않는다).

#include "res://game/world/shaders/world_light.gdshaderinc"
#ifndef THIRD_PERSON
#include "res://game/world/shaders/camo.gdshaderinc"
#include "res://game/world/shaders/held.gdshaderinc"
#endif

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D grunge : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.8);
uniform vec3 polymer : source_color = vec3(0.8);
// 잔 알갱이의 1m당 반복 수와 세기.
uniform float grain_scale = 36.0;
uniform float grain = 1.0;

// 스스로 보이는 조준점이 내는 빛.
const float DOT_GLOW = 0.6;

varying vec3 model_position;
varying vec3 model_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	model_position = VERTEX;
	model_normal = NORMAL;
#ifndef THIRD_PERSON
	Z_CLIP_SCALE = HELD_DEPTH;
#endif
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
		vec3 painted = texture(albedo_map, UV).rgb;
		float metal = smoothstep(0.1, 0.6, orm.b);
		float dot_light = 1.0 - smoothstep(0.03, 0.10, orm.g);
		vec3 color = painted * mix(mix(polymer, tint, metal), vec3(1.0), dot_light);
		float rough = mix(orm.g, 0.6, dot_light);
		// 쇠는 알루미늄보다 둘레를 더 비춘다.
		float plating = mix(0.24, 0.52, smoothstep(0.86, 0.98, orm.b));
		bool plated = false;
#ifndef THIRD_PERSON
		vec3 side = abs(model_normal);
		if (camo > 0) {
			// 칠은 구운 텍스처의 밝고 어두움(홈, 닳은 자리)을 따라간다. 쇠에는 옅게, 금·크롬은 온몸에 입힌다.
			vec2 spot = side.x > side.y ? model_position.zy : model_position.zx;
			float worn = clamp(dot(painted, vec3(0.9)) + 0.45, 0.55, 1.15);
			float covered = mix(0.96, mix(0.55, 0.95, camo_metal), metal) * (1.0 - dot_light);
			color = mix(color, camo_color(spot) * worn * 0.62, covered);
			rough = mix(rough, camo_rough, covered * 0.8);
			plating = mix(plating, 0.7, camo_metal * covered);
			plated = camo_metal > 0.0;
		}
#endif
#if !defined(LOW_GRAPHICS) && !defined(THIRD_PERSON)
		vec3 share = abs(model_normal);
		vec2 at = share.y > share.x && share.y > share.z ? model_position.xz
			: (share.x > share.z ? model_position.zy : model_position.xy);
		vec3 speck = texture(grunge, at * grain_scale).rgb;
		vec3 broad = texture(grunge, at * grain_scale * 0.05).rgb;
		// 플라스틱은 오톨도톨하게, 쇠는 거의 매끈하게. 넓은 얼룩(broad)은 때처럼 보여 아주 옅게만 둔다.
		float rougher = mix(0.20, 0.07, metal) * grain * (1.0 - dot_light);
		color *= 1.0 + (speck.g - 0.5) * rougher + (broad.r - 0.5) * 0.03 * grain;
		rough += (speck.g - 0.5) * mix(0.18, 0.10, metal) * grain + (broad.g - 0.5) * 0.06 * grain;
#endif
#ifndef LOW_GRAPHICS
#ifdef THIRD_PERSON
		NORMAL_MAP = texture(normal_map, UV).rgb;
#else
		// held_glow도 둥글린 모서리와 각인의 골을 보게 여기서 바로 기울인다.
		vec2 tilt = texture(normal_map, UV).rg * 2.0 - 1.0;
		NORMAL = normalize(TANGENT * tilt.x + BINORMAL * tilt.y
			+ NORMAL * sqrt(max(1.0 - dot(tilt, tilt), 0.04)));
#endif
#endif
#ifdef THIRD_PERSON
		vec3 light = baked_light(world_position, n);
#else
		vec3 light = held_light(world_position, n);
#endif
		ROUGHNESS = clamp(rough, 0.27, 1.0);
		// 쇠를 온전한 금속으로 두면 하늘색을 그대로 비춰 윗면이 남색이 된다. 조금만 금속으로 다루고,
		// 위를 보는 면은 따뜻한 쪽으로 살짝 물들여 파란 하늘빛을 누른다(더 물들이면 갈색 녹처럼 보인다).
		color *= mix(vec3(1.0), vec3(1.05, 1.0, 0.91), max(n.y, 0.0));
		METALLIC = (plated ? 1.0 : metal) * plating * light.x;
		SPECULAR = 0.3 * light.x;
		// 조준점은 햇빛에 하얗게 날아가지 않게 둘레의 빛을 거의 받지 않고, 대신 스스로 빛난다.
		vec3 dot_glow = color * dot_light * DOT_GLOW;
		color *= 1.0 - 0.85 * dot_light;
		ALBEDO = color;
		AO = orm.r * light.x;
		sun_visible = sun_visibility(world_position, n, false);
#ifdef THIRD_PERSON
		EMISSION = color * bounced(light.y, world_position, n) * orm.r;
#else
		EMISSION = color * held_glow(light.y, world_position, n, NORMAL, sun_visible) * orm.r;
		// 형광 섬유와 흰 점은 역광과 그늘에서도 배경에 묻히지 않는다.
		EMISSION += dot_glow;
#endif
	}
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
