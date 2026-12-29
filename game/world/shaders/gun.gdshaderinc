// 총과 부착물의 재질. 구운 텍스처(색, 노멀, AO·거칠기·금속)는 물리값 그대로다: 색과 거칠기, 닳은 자리는
// tools/asset_pipeline/gun_paint.py가 정하고, 여기서는 빛만 계산한다.
// - 쇠는 비추는 것으로 쇠처럼 보인다: 하늘·지평선·바닥이 그려진 둘레 그림(gun_sky)을 거칠기만큼 흐려 비춘다.
// - 모델 좌표로 읽는 잔무늬(gun_detail)를 더해, 정조준처럼 텍스처가 서너 배로 늘어나는 거리에서도 폴리머는
//   오톨도톨하고 쇠에는 손자국과 긁힌 자국이 보인다.
// ORM의 B는 금속(0 폴리머·나무, 1 맨쇠). 거칠기가 0인 곳은 스스로 보이는 조준점이다.
// 켜는 것: LOW_GRAPHICS(노멀과 잔무늬를 읽지 않는다), THIRD_PERSON(다른 병사가 든 총: 잔무늬를 읽지 않는다).

#include "res://game/world/shaders/world_light.gdshaderinc"
#include "res://game/world/shaders/camo.gdshaderinc"
#include "res://game/world/shaders/held.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D detail_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D sky_map : filter_linear_mipmap, repeat_enable, hint_default_black;
// 대신 든 총(gun_models.gd)의 플라스틱에 곱하는 색. 제 모델이 오면 흰색이다.
uniform vec3 polymer : source_color = vec3(1.0);

// 스스로 보이는 조준점이 내는 빛.
const float DOT_GLOW = 0.6;
// 잔무늬의 1m당 반복 수(결, 얼룩)와 세기.
const float GRAIN_SCALE = 36.0;
const float SMEAR_SCALE = 3.3;
const float SMEAR = 0.24;
// 결의 기울기(x 폴리머와 나무, y 쇠).
const vec2 GRAIN = vec2(0.46, 0.13);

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
		float metal = orm.b;
		float dot_light = 1.0 - smoothstep(0.03, 0.10, orm.g);
		vec3 color = painted * mix(polymer, vec3(1.0), max(smoothstep(0.10, 0.35, metal), dot_light));
		float rough = mix(orm.g, 0.6, dot_light);
		vec3 side = abs(model_normal);
		if (camo > 0) {
			// 칠은 구운 텍스처의 밝고 어두움(홈, 닳은 자리)을 따라간다. 쇠에는 옅게, 금·크롬은 온몸에 입힌다.
			vec2 spot = side.x > side.y ? model_position.zy : model_position.zx;
			float bright = dot(painted, vec3(0.333));
			float worn = clamp(bright * 1.6 + 0.42, 0.55, 1.15) * mix(0.55, 1.0, orm.r);
			float bare = smoothstep(0.42, 0.62, bright) * smoothstep(0.55, 0.8, metal);
			float covered = mix(0.96, mix(0.55, 0.95, camo_metal), smoothstep(0.2, 0.6, metal));
			covered *= (1.0 - dot_light) * (1.0 - 0.6 * bare);
			color = mix(color, camo_color(spot) * worn * 0.62, covered);
			rough = mix(rough, camo_rough, covered * 0.8);
			metal = mix(metal, 0.75 * camo_metal, covered);
		}
#ifndef LOW_GRAPHICS
#ifdef THIRD_PERSON
		NORMAL_MAP = texture(normal_map, UV).rgb;
#else
		vec2 tilt = texture(normal_map, UV).rg * 2.0 - 1.0;
		vec3 bent = normalize(TANGENT * tilt.x + BINORMAL * tilt.y
			+ NORMAL * sqrt(max(1.0 - dot(tilt, tilt), 0.04)));
		// 잔무늬: 면이 보는 쪽의 두 축에 편다.
		bool level = side.y > side.x && side.y > side.z;
		bool flank = !level && side.x > side.z;
		vec2 at = level ? model_position.xz : (flank ? model_position.zy : model_position.xy);
		vec3 across = flank ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		vec3 along = level ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
		vec2 bump = texture(detail_map, at * GRAIN_SCALE).rg - 0.5;
		float smear = texture(detail_map, at * SMEAR_SCALE).b - 0.5;
		bump *= mix(GRAIN.x, GRAIN.y, smoothstep(0.2, 0.7, metal)) * (1.0 - dot_light) * smoothstep(0.28, 0.5, rough);
		vec3 lean = (across * bump.x + along * bump.y);
		NORMAL = normalize(bent - (VIEW_MATRIX * MODEL_MATRIX * vec4(lean, 0.0)).xyz);
		rough += smear * SMEAR * (1.0 - dot_light) * (1.0 - 0.6 * smoothstep(0.6, 0.85, rough));
		color *= 1.0 + smear * 0.10;
#endif
#endif
		rough = clamp(rough, 0.20, 1.0);
		ROUGHNESS = rough;
#ifdef THIRD_PERSON
		vec3 light = baked_light(world_position, n);
		// 남이 든 총은 엔진의 하늘을 비춘다. 온전한 금속으로 두면 윗면이 남색이 되므로 조금만 금속으로 다룬다.
		// 위를 보는 면은 따뜻한 쪽으로 살짝 물들여 파란 하늘빛을 누른다.
		color *= mix(vec3(1.0), vec3(1.05, 1.0, 0.91), max(n.y, 0.0));
		METALLIC = metal * mix(0.45, 1.0, camo_metal * float(camo > 0)) * light.x;
		SPECULAR = 0.4 * light.x;
#else
		vec3 light = held_light(world_position, n);
		METALLIC = metal;
		SPECULAR = 0.5;
		// 가려진 틈은 둘레를 비추지 못한다.
		float open = orm.r * orm.r;
		vec3 way = reflect(-VIEW, NORMAL);
		vec3 seen = mirrored(sky_map, mat3(INV_VIEW_MATRIX) * way, way, rough);
		RADIANCE = vec4(seen * open * light.x * light.x, 1.0);
#endif
		// 조준점은 햇빛에 하얗게 날아가지 않게 둘레의 빛을 거의 받지 않고, 대신 스스로 빛난다.
		vec3 dot_glow = color * dot_light * DOT_GLOW;
		color *= 1.0 - 0.85 * dot_light;
		ALBEDO = color;
		AO = orm.r * light.x;
		sun_visible = sun_visibility(world_position, n, false);
#ifdef THIRD_PERSON
		EMISSION = color * bounced(light.y, world_position, n) * orm.r;
#else
		// 쇠는 스스로 퍼뜨리는 빛이 없다.
		float spread = 1.0 - 0.72 * metal;
		EMISSION = color * held_glow(light.y, world_position, n, NORMAL, sun_visible) * orm.r * spread;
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
