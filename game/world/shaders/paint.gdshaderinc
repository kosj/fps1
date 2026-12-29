// 텍스처 없이 칠한 물체(합친 배경 구조물, 탱크, 드럼통)의 재질: 색 하나에 얼룩, 빗물 자국, 녹을 얹는다.
// 켜는 것: LOW_GRAPHICS, VERTEX_PAINT 정점 색을 곱한다(harbor_dressing.merged로 합친 메시. 알파 0은 땅보다
// 낮은 수로 바닥에 선 것, 0.5는 유리: 어두운 속에 하늘과 땅이 비친다),
// FAR 경기장 밖 배경(구운 빛과 그림자를 읽지 않는다),
// SWAY 바람에 움직이는 장식(game/world/breeze.gd. 정점을 옮기고 양면을 그린다).

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D grunge : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 grime : source_color = vec3(0.2, 0.15, 0.11);
uniform float grime_amount = 0.5;
uniform float roughness = 0.6;
uniform float metallic = 0.0;

// 그 맵의 공기 중 물체가 받는 밝기. 유리에 비치는 하늘의 밝기로 쓴다. world_light.gd가 채운다.
global uniform vec3 air_light;

varying vec3 paint;
varying float sunk;
varying float glass;
#ifdef SWAY
#include "res://game/world/shaders/sway.gdshaderinc"
// 움직이기 전의 자리. 얼룩은 여기서 읽어야 천을 따라 같이 움직인다.
varying vec3 rest;
#endif

void vertex() {
#ifdef SWAY
	rest = VERTEX;
	stir(VERTEX, NORMAL, CUSTOM0, CUSTOM1, TIME);
#endif
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
#ifdef VERTEX_PAINT
	paint = painted_color(COLOR.rgb);
	sunk = step(COLOR.a, 0.25);
	glass = step(COLOR.a, 0.75) - sunk;
#else
	paint = vec3(1.0);
	sunk = 0.0;
	glass = 0.0;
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
		vec3 at = world_position;
#ifdef SWAY
		// 뒤에서 본 천은 법선을 뒤집는다. 얇은 천이라 해를 등진 면도 조금 비친다.
		n = FRONT_FACING ? n : -n;
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		vec3 stain = rest;
#else
		vec3 stain = at;
#endif
		vec3 share = abs(n);
		// 둥근 옆면에서 이음매가 보이지 않게 두 방향을 섞는다. 위아래 면은 한 방향이면 된다.
		vec3 marks;
		vec3 fine;
		if (share.y > 0.75) {
			marks = texture(grunge, stain.xz * 0.05).rgb;
			fine = texture(grunge, stain.xz * 0.37).rgb;
			marks.b = 0.0;
		} else {
			float turn = smoothstep(0.35, 0.65, share.x / (share.x + share.z));
			vec3 a = texture(grunge, vec2(stain.x * 0.11, stain.y * 0.03)).rgb;
			vec3 b = texture(grunge, vec2(stain.z * 0.11, stain.y * 0.03)).rgb;
			marks = mix(a, b, turn);
			fine = mix(texture(grunge, stain.xy * 0.37), texture(grunge, stain.zy * 0.37), turn).rgb;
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
#ifdef VERTEX_PAINT
		if (glass > 0.5) {
			// 유리: 하늘은 위로 튕긴 눈길에, 어두운 땅은 아래로 튕긴 눈길에 비친다. 그래서 창의 아래쪽이 어둡고,
			// 움직이면 비친 지평선이 창 위를 오르내린다. 비스듬히 볼수록 더 비친다.
			vec3 look = normalize(CAMERA_POSITION_WORLD - at);
			vec3 bounce = reflect(-look, normalize(n + (fine - 0.5) * 0.035));
			float mirror = 0.14 + 0.66 * pow(1.0 - max(dot(n, look), 0.0), 3.0);
			float sky = smoothstep(-0.10, 0.30, bounce.y + (marks.r - 0.5) * 0.16);
			ALBEDO = mix(tint * paint, grime, rust * 0.35) * (1.0 - mirror);
			EMISSION += air_light * mix(vec3(0.16, 0.15, 0.14), vec3(0.86, 0.95, 1.0), sky) * mirror * open;
			ROUGHNESS = 0.12;
			METALLIC = 0.0;
			SPECULAR = 0.25 * open;
		}
#endif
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
