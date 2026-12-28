// 텍스처 없이 칠한 물체(합친 배경 구조물, 탱크, 드럼통)의 재질: 색 하나에 얼룩, 빗물 자국, 녹을 얹는다.
// 켜는 것: LOW_GRAPHICS, VERTEX_PAINT 정점 색을 곱한다(harbor_dressing.merged로 합친 메시. 알파 0은 땅보다
// 낮은 수로 바닥에 선 것),
// FAR 경기장 밖 배경(구운 빛과 그림자를 읽지 않는다).

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D grunge : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 grime : source_color = vec3(0.2, 0.15, 0.11);
uniform float grime_amount = 0.5;
uniform float roughness = 0.6;
uniform float metallic = 0.0;

varying vec3 paint;
varying float sunk;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
#ifdef VERTEX_PAINT
	paint = painted_color(COLOR.rgb);
	sunk = 1.0 - COLOR.a;
#else
	paint = vec3(1.0);
	sunk = 0.0;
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
		vec3 share = abs(n);
		vec3 at = world_position;
		// 둥근 옆면에서 이음매가 보이지 않게 두 방향을 섞는다. 위아래 면은 한 방향이면 된다.
		vec3 marks;
		vec3 fine;
		if (share.y > 0.75) {
			marks = texture(grunge, at.xz * 0.05).rgb;
			fine = texture(grunge, at.xz * 0.37).rgb;
			marks.b = 0.0;
		} else {
			float turn = smoothstep(0.35, 0.65, share.x / (share.x + share.z));
			vec3 a = texture(grunge, vec2(at.x * 0.11, at.y * 0.03)).rgb;
			vec3 b = texture(grunge, vec2(at.z * 0.11, at.y * 0.03)).rgb;
			marks = mix(a, b, turn);
			fine = mix(texture(grunge, at.xy * 0.37), texture(grunge, at.zy * 0.37), turn).rgb;
		}
		vec3 color = tint * paint;
		color *= 0.82 + 0.36 * mix(marks.r, fine.r, 0.35);
		float rust = smoothstep(0.66, 1.05, marks.b * 0.75 + fine.g * 0.4) * 0.6;
		rust = max(rust, smoothstep(0.84, 0.99, fine.g) * 0.5);
#ifndef FAR
		vec3 light = baked_light(at, n);
		float open = light.x;
		float low = exp(-above_floor(at.y, sunk) * 3.0);
		rust = max(rust, smoothstep(0.4, 1.0, low + (fine.r - 0.5) * 0.7));
#else
		vec3 light = vec3(1.0, 0.3, 1.0);
		float open = 1.0;
#endif
		color = mix(color, grime * (0.6 + 0.8 * fine.r), clamp(rust * grime_amount, 0.0, 0.9));
		ALBEDO = color;
		ROUGHNESS = clamp(roughness + rust * 0.3 + (marks.r - 0.5) * 0.15, 0.05, 1.0);
		METALLIC = metallic * (1.0 - rust) * open;
		SPECULAR = 0.4 * open;
		AO = open * (0.55 + 0.45 * light.z);
#ifdef FAR
		// 구운 빛이 없는 먼 구조물: 아래를 보는 면과 해를 등진 면을 어둡게 해 입체가 보이게 한다.
		AO *= 0.62 + 0.20 * n.y + 0.18 * dot(n, sun_back);
#endif
		EMISSION = color * bounced(light.y, at, n);
#ifdef FAR
		sun_visible = 1.0;
#else
		sun_visible = dot(n, sun_back) > 0.0 ? sun_visibility(at, n, true) : 0.0;
#endif
	}
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
