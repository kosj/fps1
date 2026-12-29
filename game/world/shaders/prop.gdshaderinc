// 맵 소품과 엄폐물 모델의 재질. 같은 시트를 쓰는 모델은 모두 이 재질 하나를 쓴다(game/world/prop_field.gd).
// 시트는 두 장이다: sheet의 RGB 색과 A 칠 가면(1이면 칠 색을 곱하고 0이면 녹, 쇠, 딱지처럼 제 색 그대로),
// relief의 RG 노멀 x·y, B 거칠기, A 금속(tools/asset_pipeline/make_cover_sheet.py, make_prop_trim.py).
// COLOR.rgb 칠 색(sRGB, 인스턴스 색이 곱해진다), COLOR.a 구운 가림.
// 켜는 것: LOW_GRAPHICS(노멀 맵과 반짝임을 뺀다), MERGED 먼 모습을 하나로 합친 메시(CUSTOM0 = 그 물건의 가운데와
// 가까운 모습으로 바뀌는 거리. 카메라 near_from이 그 안에 들면 사라지고 가까운 모습이 대신한다).

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
// R 큰 얼룩, G 잔 얼룩, B 세로로 흐른 자국 (tools/asset_pipeline/make_grunge.py).
uniform sampler2D grunge : filter_linear_mipmap, repeat_enable;
// 금속을 얼마나 믿을지(relief에 A가 없는 옛 시트는 0).
uniform float metals = 1.0;
// 위를 보는 면에 앉은 것(도시의 먼지, 사막의 모래, 눈)의 색과 양.
uniform vec3 settled : source_color = vec3(0.46, 0.43, 0.38);
uniform float settled_amount = 0.35;
// 땅에서 튄 흙의 색과 양.
uniform vec3 splash : source_color = vec3(0.26, 0.23, 0.19);
uniform float splash_amount = 0.55;
// 시트의 알파가 0이 되지 않게 둔 바닥값(tools/asset_pipeline/sheetkit.py).
const float LEAST = 0.1;
#ifdef MERGED
uniform vec3 near_from = vec3(0.0, -100000.0, 0.0);
#endif

varying vec3 paint;
varying float crease;
varying vec3 baked;
varying float mark;

void vertex() {
#ifdef MERGED
	vec3 middle = CUSTOM0.xyz;
	if (!in_shadow_map(PROJECTION_MATRIX) && distance(middle, near_from) < CUSTOM0.w) {
		VERTEX = middle;
	}
#else
	vec3 middle = MODEL_MATRIX[3].xyz;
#endif
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	paint = painted_color(COLOR.rgb);
	crease = COLOR.a;
	baked = baked_light(world_position, world_normal);
	mark = fract(sin(dot(floor(middle * 4.0), vec3(12.99, 78.23, 37.72))) * 43.7585);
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
		vec4 texel = texture(sheet, UV);
		vec3 color = texel.rgb * mix(vec3(1.0), paint, clamp((texel.a - LEAST) / (1.0 - LEAST), 0.0, 1.0));
		// 같은 모델도 하나하나 밝기가 조금 다르다.
		color *= 0.88 + 0.24 * mark;
		float low = exp(-above_floor(world_position.y) * 4.5);
		float up = smoothstep(0.55, 0.92, n.y);
#ifndef LOW_GRAPHICS
		vec2 across = n.y > 0.7 ? world_position.xz : vec2(world_position.x + world_position.z, world_position.y);
		vec3 broad = texture(grunge, across * 0.09 + mark).rgb;
		vec3 fine = texture(grunge, across * 0.63).rgb;
		float dirt = smoothstep(0.30, 0.95, low + (fine.r - 0.5) * 0.75) * splash_amount;
		// 구석과 틈에 낀 때, 옆면을 타고 흐른 물자국
		dirt = max(dirt, smoothstep(0.62, 0.30, crease + (fine.g - 0.5) * 0.3) * 0.45);
		float streak = texture(grunge, vec2(across.x * 0.31 + mark, world_position.y * 0.05)).b;
		dirt = max(dirt, smoothstep(0.62, 0.95, streak) * 0.32 * (1.0 - up));
		float dust = up * smoothstep(0.35, 0.85, broad.r * 0.55 + fine.g * 0.35 + 0.35 * settled_amount);
		dust *= settled_amount * smoothstep(0.25, 0.7, baked.x) * (0.55 + 0.45 * crease);
		color *= 0.92 + 0.16 * broad.g;
		color = mix(color, splash * (0.6 + 0.8 * fine.g), dirt * 0.8);
		color = mix(color, settled * (0.82 + 0.3 * fine.r), dust);
		vec4 bumps = texture(relief, UV);
		NORMAL_MAP = vec3(mix(bumps.rg, vec2(0.5), dust * 0.6), 1.0);
		ROUGHNESS = clamp(mix(bumps.b, 0.95, max(dirt, dust)), 0.18, 1.0);
		METALLIC = clamp((bumps.a - LEAST) / (1.0 - LEAST), 0.0, 1.0) * metals * (1.0 - max(dirt, dust)) * baked.x * 0.8;
		SPECULAR = 0.42 * baked.x * crease;
#else
		color = mix(color, splash, low * splash_amount * 0.7);
		color = mix(color, settled, up * settled_amount * 0.55 * smoothstep(0.25, 0.7, baked.x));
		ROUGHNESS = 0.9;
#endif
		ALBEDO = color;
		AO = baked.x * (0.55 + 0.45 * baked.z) * crease;
		EMISSION = color * bounced(baked.y * crease, world_position, n);
		sun_visible = dot(n, sun_back) > 0.0 ? sun_visibility(world_position, n, true) : 0.0;
	}
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
