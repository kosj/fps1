shader_type spatial;
// 연막탄의 연기 한 덩이(game/fx/smoke_cloud.gd). 눌린 공 안을 시선이 지나는 길이로 가리는 정도를 정해서,
// 가장자리는 옅고 가운데는 아무것도 비치지 않는다. 밖에서는 공의 앞면에 그리고(veil 끔), 눈이 연기 속에
// 있을 때는 눈을 둘러싼 작은 공의 안쪽에 그린다(veil 켬): 손에 든 총은 보이고 그 너머만 가린다.
// 깊이를 적으므로 뒤에 있는 불꽃과 예광탄, 먼지도 가린다.
render_mode unshaded, blend_mix, depth_draw_always, cull_disabled, shadows_disabled, fog_disabled;

// 맵의 공기 중 물체가 받는 밝기. fx_common.gdshaderinc와 같은 값이다.
global uniform vec3 air_light;
uniform sampler2D cloudy : filter_linear_mipmap, repeat_enable;
uniform vec3 center = vec3(0.0);
uniform float radius = 1.0;
// 높이가 반지름의 몇 배인지(smoke_field.gd의 FLATTEN).
uniform float flatten = 0.75;
uniform float density = 1.0;
uniform float age = 0.0;
uniform bool veil = false;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 이음매 없는 구름무늬를 세 방향에서 입힌다.
float billow(vec3 at, vec3 facing, float drift) {
	vec3 share = facing * facing;
	return texture(cloudy, at.zy + vec2(drift, 0.0)).r * share.x
		+ texture(cloudy, at.xz + vec2(0.0, drift)).r * share.y
		+ texture(cloudy, at.xy - vec2(drift, 0.0)).r * share.z;
}

void fragment() {
	if (FRONT_FACING == veil) {
		discard;
	}
	vec3 squash = vec3(1.0, 1.0 / flatten, 1.0);
	vec3 eye = (CAMERA_POSITION_WORLD - center) * squash;
	vec3 way = normalize((world - CAMERA_POSITION_WORLD) * squash);
	float along = dot(eye, way);
	float room = along * along - dot(eye, eye) + radius * radius;
	if (room <= 0.0) {
		discard;
	}
	float reach = sqrt(room);
	float start = max(-along - reach, 0.0);
	float chord = max(reach - along - start, 0.0);
	// 멀리서는 겉면의, 속에서는 조금 앞의 무늬가 보인다.
	vec3 at = (eye + way * (start + (veil ? 1.4 : 0.0))) / radius;
	vec3 facing = normalize(at + 0.001);
	float puffs = billow(at * 0.55, facing, age * 0.012);
	puffs = mix(puffs, billow(at * 1.35 + 0.37, facing, -age * 0.02), 0.4);
	ALPHA = 1.0 - exp(-chord * density * mix(0.9, 2.6, puffs));
	// 위는 밝고 아래와 골은 어둡다.
	vec3 color = air_light * mix(0.52, 0.98, clamp(puffs * 0.85 + at.y * 0.28 + 0.12, 0.0, 1.0));
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(color, vec3(2.2));
}
