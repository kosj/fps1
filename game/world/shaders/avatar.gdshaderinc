// 병사의 재질. 옷과 장비는 편마다 다른 그림(아군의 야전 얼룩무늬, 적의 짙은 도시 차림)의 제 색이고, 완장과 어깨와
// 가슴의 판, 모자 띠와 두건, 어깨 갑옷만 팀 색이다(ORM 그림의 R이 0.9 이상, tools/asset_pipeline/soldier_paint.py).
// 멀어지면 옷도 R에 적힌 만큼 팀 색으로 물들어, 완장이 점이 되는 거리에서도 편이 보인다.
// 윤곽에는 팀 색 테두리 빛을 얹고 멀수록 세게 해서, 24 m 밖의 작은 병사가 비슷한 색의 벽 앞에서도 떠 보이게
// 한다(휴대폰에서 적은 30픽셀 남짓이다).
// 생존의 중화기병과 저거넛은 몸을 부풀리고, 감염자는 옷이 썩고 살이 드러나며 눈이 빛난다.
// 정점 색의 R은 부품 번호(16/255씩)다. 고르지 않은 부품(반대편 왼손 모양, 갑옷, 덧단 장비)은 한 점으로 접어서,
// 사람마다 차림이 달라도 메시와 그리기 호출은 하나다.

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D orm_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 team : source_color = vec3(0.75, 0.25, 0.2);
uniform float rim_strength = 1.0;
// 보이는 부품의 비트(game/player/avatar_look.gd). 0번은 몸이다.
uniform int shown_parts = 3;
// 남다른 모습(avatar_look.gd): 몸을 부풀리는 두께, 눈구멍(ORM의 B가 1)이 내는 빛, 감염된 정도.
uniform float bulk = 0.0;
uniform vec3 eyes : source_color = vec3(0.0);
uniform float sick = 0.0;
// 감염자의 살빛. 얼굴 가리개와 장갑(ORM의 B가 0.5) 자리가 이 색이 된다.
uniform vec3 flesh : source_color = vec3(0.60, 0.66, 0.50);
// 팀 색 자리의 밝기에 곱하는 값 [가까이, 멀리]: 그림의 회색은 0.63쯤이다. 해 아래에서
// 팀 색이 하얗게 뜨지 않도록 가까이서는 팀 색보다 조금 짙다.
const vec2 DYE_GAIN = vec2(1.16, 1.65);
// 옷이 물드는 정도에 곱하는 값 [가까이, 멀리]와, 멀리서 물든 옷의 밝기(그림의 짙은 회색으로는 색이 보이지 않는다).
const vec2 TINT = vec2(0.14, 1.25);
const float TINT_TONE = 0.46;

varying float distance_to_eye;

void vertex() {
	if ((shown_parts & (1 << int(COLOR.r * 15.9375 + 0.5))) == 0) {
		VERTEX = vec3(0.0);
	} else {
		VERTEX += NORMAL * bulk;
	}
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	distance_to_eye = distance(world_position, CAMERA_POSITION_WORLD);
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
		// 노멀 그림의 B는 두 벌이 함께 쓰는 잔 음영이다(0.5가 1배).
		vec3 relief = texture(normal_map, UV).rgb;
		vec3 texel = texture(albedo_map, UV).rgb * relief.b * 2.0;
		vec3 orm = texture(orm_map, UV).rgb;
		float far = smoothstep(4.0, 21.0, distance_to_eye);
		float mark = smoothstep(0.76, 0.90, orm.r);
		float dye = max(mark, min(orm.r * mix(TINT.x, TINT.y, far), 1.0));
		float luma = dot(texel, vec3(0.3, 0.55, 0.15));
		if (!OUTPUT_IS_SRGB) {
			luma = pow(luma, 1.0 / 2.2);
		}
		float tone = mix(luma, max(luma, TINT_TONE), far * (1.0 - mark) * 0.8);
		vec3 color = mix(texel, team * min(tone * mix(DYE_GAIN.x, DYE_GAIN.y, far), 1.0), dye);
		float lens = smoothstep(0.70, 0.95, orm.b);
		if (sick > 0.0) {
			// 얼룩은 옷 그림을 크게 늘려 읽은 것이다(노이즈 그림을 따로 두지 않는다).
			float rot = smoothstep(0.30, 0.46, texture(albedo_map, UV.yx * 2.3 + 0.37).g);
			float skin = smoothstep(0.25, 0.42, orm.b) * (1.0 - lens);
			color = mix(color, vec3(0.13, 0.11, 0.07), sick * rot * mix(0.72, 0.25, far) * (1.0 - skin));
			color = mix(color, flesh * (0.55 + 0.45 * rot + luma * 0.5), sick * skin);
		}
		vec3 light = baked_light(world_position, n);
		float open = light.x * (0.6 + 0.4 * light.z);
#ifndef LOW_GRAPHICS
		NORMAL_MAP = vec3(relief.rg, 1.0);
		ROUGHNESS = clamp(orm.g, 0.2, 1.0);
#else
		ROUGHNESS = 0.9;
#endif
		SPECULAR = 0.3;
		ALBEDO = color;
		AO = max(open, 0.25);
		float edge = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
		float rim = pow(edge, mix(3.0, 1.7, far)) * mix(0.25, 0.8, far) * rim_strength;
		// 테두리 빛과, 멀수록 조금씩 스스로 밝아지는 몫(그늘 속의 먼 적도 윤곽을 잃지 않는다).
		EMISSION = shown(pow(color, vec3(2.2)) * (bounce_light * light.y + blast_on(world_position, n))
			+ pow(team, vec3(2.2)) * (rim * 0.8 + far * 0.10 * dye + mark * 0.05) + pow(eyes, vec3(2.2)) * lens * 2.2);
		// 해를 등지는 경계를 부드럽게 넘긴다(칼로 자르면 각진 면의 모양이 소매와 어깨에 그대로 드러난다).
		float turned = smoothstep(0.0, 0.35, dot(n, sun_back));
		sun_visible = turned > 0.0 ? turned * sun_visibility(world_position, n, false) : 0.0;
	}
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
