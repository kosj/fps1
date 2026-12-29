shader_type spatial;
// 바닥에 떨어지는 탄피와 탄띠 고리(game/fx/casing_pool.gd). 쏜 뒤의 놋쇠라 금빛보다 때와 그을음이 앞선다.
// 거칠기는 그림의 밝기에서 얻는다: 밝은 놋쇠는 매끈하고 그을음과 홈은 거칠다. 밑동(uv.x가 작은 쪽)과 달리
// 산탄의 붉은 통은 쇠가 아니다.
// INSTANCE_CUSTOM: x 손에 든 총처럼 깊이를 누르는 정도(막 튀어나온 동안), y 남아 있는 정도(사라질 때 1에서 0).

#include "res://game/world/shaders/world_light.gdshaderinc"
#include "res://game/world/shaders/held.gdshaderinc"

uniform sampler2D skin : source_color, filter_linear_mipmap, repeat_disable;
// 총과 같은 둘레 그림을 비춘다(game/weapons/gun_look.gd의 SKY).
uniform sampler2D sky_map : filter_linear_mipmap, repeat_enable, hint_default_black;

varying flat float left;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	left = INSTANCE_CUSTOM.y;
	Z_CLIP_SCALE = mix(1.0, HELD_DEPTH, INSTANCE_CUSTOM.x);
}

void fragment() {
	// 점점이 비며 사라진다(반투명으로 두면 그리는 차례가 따로 든다).
	float grid = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	if (left < 0.999 && grid > left) {
		discard;
	}
	if (in_shadow_map(PROJECTION_MATRIX)) {
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
		sun_visible = 0.0;
		EMISSION = packed_depth(-VERTEX.z / SUN_RANGE);
	} else {
		vec3 n = normalize(world_normal);
		vec3 color = texture(skin, UV).rgb;
		float bright = max(color.r, max(color.g, color.b));
		// 붉은 플라스틱: 초록이 빨강의 삼분의 일도 안 된다.
		float brass = smoothstep(0.30, 0.45, (OUTPUT_IS_SRGB ? pow(color.g / max(color.r, 0.01), 2.2)
			: color.g / max(color.r, 0.001)) * 2.0);
		vec3 light = baked_light(world_position, n);
		ROUGHNESS = mix(0.62, 0.27, smoothstep(0.08, 0.5, bright) * brass);
		METALLIC = brass * 0.78 * light.x;
		SPECULAR = 0.45 * light.x;
		vec3 way = reflect(-VIEW, NORMAL);
		vec3 seen = mirrored(sky_map, mat3(INV_VIEW_MATRIX) * way, way, ROUGHNESS);
		RADIANCE = vec4(seen * light.x * light.x, 1.0);
		ALBEDO = color;
		AO = light.x;
		sun_visible = sun_visibility(world_position, n, false);
		EMISSION = color * bounced(light.y, world_position, n);
	}
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
