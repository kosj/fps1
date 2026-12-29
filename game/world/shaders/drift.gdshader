shader_type spatial;
// 떠다니는 눈송이와 먼지(game/world/drift.gd). VERTEX는 자리가 아니라 상자 안의 씨앗(0~1), UV는 세모의 귀퉁이다.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled,
	skip_vertex_transform;

global uniform sampler3D light_volume : filter_linear, repeat_disable;
global uniform vec3 volume_origin;
global uniform vec3 volume_scale;
global uniform vec3 air_light;

uniform vec3 span = vec3(20.0, 10.0, 20.0); // 카메라를 가운데 둔 상자의 크기(m)
uniform vec3 flow = vec3(1.0, -1.0, 0.0); // 흐르는 속도(m/s)
uniform float swirl = 0.3; // 이리저리 맴도는 폭(m)
uniform float size = 0.012; // 반지름(m)
uniform float strength = 0.8;
uniform vec3 tint : source_color = vec3(1.0);

// 멀리서도 이만큼의 점(반지름, 화면 픽셀)으로는 보인다.
const float LEAST = 0.75;

varying float cover;

void vertex() {
	vec3 eye = CAMERA_POSITION_WORLD;
	float own = fract(dot(VERTEX, vec3(13.1, 71.7, 37.3)));
	vec3 at = VERTEX * span + flow * (TIME * (0.7 + 0.6 * own));
	float t = TIME * (0.6 + 0.8 * own) + own * 40.0;
	at += swirl * vec3(sin(t), 0.35 * sin(t * 1.7), cos(t * 0.83));
	vec3 offset = mod(at - eye, span) - span * 0.5;
	at = eye + offset;
	float away = length(offset);
	// 상자의 벽에서 갑자기 나타나지 않게, 눈앞을 덮지 않게 옅어진다.
	vec3 edge = abs(offset) / (span * 0.5);
	float fade = 1.0 - smoothstep(0.7, 1.0, max(edge.x, max(edge.y, edge.z)));
	fade *= smoothstep(0.5, 1.6, away);
	if (volume_scale.x > 0.0) {
		vec3 where = (at - volume_origin) * volume_scale;
		fade *= smoothstep(0.35, 0.6, texture(light_volume, where.xzy).r);
	}
	float pixel = away * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float wide = size * (0.6 + 0.8 * own);
	float drawn = max(wide, pixel * LEAST);
	// 억지로 키운 만큼은 옅게 한다.
	cover = strength * fade * mix(1.0, wide / drawn, 0.6);
	if (cover < 0.02) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else {
		VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(UV * drawn, 0.0);
	}
}

void fragment() {
	ALBEDO = tint * min(air_light * 1.15, vec3(1.0));
	ALPHA = cover * (1.0 - smoothstep(0.35, 1.0, length(UV)));
}
