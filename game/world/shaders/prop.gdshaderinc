// 맵 소품 꾸러미(maps/props/kit.glb)의 재질. 소품이 모두 이 재질 하나를 쓰고, 띠 텍스처 두 장을 함께 읽는다
// (tools/asset_pipeline/make_prop_trim.py, build_prop_kit.py). 배치는 game/world/props.gd.
// COLOR.rgb 칠 색(sRGB, 인스턴스 색이 곱해진다), COLOR.a 구운 가림. 하늘빛은 소품 크기에서 거의 같으므로
// 정점에서 읽는다. 켜는 것: LOW_GRAPHICS(노멀 맵과 반짝임을 뺀다).

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_enable;
// R, G 노멀의 x와 y, B 거칠기.
uniform sampler2D relief : filter_linear_mipmap, repeat_enable;

varying vec3 paint;
varying float crease;
varying vec3 baked;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	paint = painted_color(COLOR.rgb);
	crease = COLOR.a;
	baked = baked_light(world_position, world_normal);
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
		vec3 color = texture(sheet, UV).rgb * paint;
		// 바닥에 가까울수록 흙먼지가 앉는다.
		float dust = exp(-above_floor(world_position.y) * 5.0) * 0.35;
		color = mix(color, color * vec3(0.62, 0.56, 0.48), dust);
#ifndef LOW_GRAPHICS
		vec3 bumps = texture(relief, UV).rgb;
		NORMAL_MAP = vec3(bumps.rg, 1.0);
		ROUGHNESS = clamp(bumps.b, 0.3, 1.0);
		SPECULAR = 0.4 * baked.x * crease;
#else
		ROUGHNESS = 0.9;
#endif
		ALBEDO = color;
		AO = baked.x * (0.6 + 0.4 * baked.z) * crease;
		EMISSION = color * bounced(baked.y * crease, world_position, n);
		sun_visible = dot(n, sun_back) > 0.0 ? sun_visibility(world_position, n, true) : 0.0;
	}
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
