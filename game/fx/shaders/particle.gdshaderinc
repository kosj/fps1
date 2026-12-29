// 연기, 먼지, 불덩이, 불티, 파편 한 조각. 수백 개가 멀티메시 하나(그리기 호출 한 번)이고, 움직임은
// 태어난 시각에서 여기서 계산한다. 인스턴스의 행렬은 자리가 아니라 값 묶음이다(game/fx/fx_hub.gd emit):
//   0열 속도, 1열 (태어난 시각, 수명, 처음 크기), 2열 (끝 크기, 중력, 공기 저항), 3열 태어난 자리
//   COLOR 물체 색과 가림, INSTANCE_CUSTOM (칸 번호, 장면 수, 돌림, 열의 세기)
//   장면 수가 0이면 두 칸짜리 큰 그림. 돌림이 100 이상이면 속도 방향으로 늘인다(배율 = 값 - 100),
//   -100 이하면 돌리지 않고 세워 둔다(먼지 기둥).
// 색에 가림을 미리 곱해 내보내므로(premul) 연기와 불빛을 한 번에 그린다.
// SOFT_EDGE를 정하고 넣으면 화면의 깊이를 읽어, 바닥과 벽에 닿는 자리를 풀어 그린다. 저사양은 깊이를 읽지 않고,
// 큰 불빛(GLOW, FLARE, STAR)만 바닥에 잘리는 줄 위로 옅어지게 한다.

#include "res://game/fx/shaders/fx_common.gdshaderinc"

varying vec2 uv_now;
varying vec2 uv_next;
varying vec3 look; // 다음 장면과 섞는 비율, 가림, 열의 세기
varying vec2 edge; // 깊이를 읽을 때: 판의 깊이와 풀리는 두께(m). 아닐 때: 잘리는 높이와 이 점의 높이(m).

// 카메라 쪽으로 당기는 거리(크기의 몇 배).
const float PULL = 0.35;
#ifdef SOFT_EDGE
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
#else
// 저사양에서 바닥에 잘리는 줄을 옅게 하는 칸(fx_hub.gd의 GLOW, FLARE, STAR)과 가장 작은 크기(m).
const float LIGHT_CELLS[3] = {31.0, 52.0, 54.0};
const float LIGHT_SIZE = 2.0;
#endif

void vertex() {
	vec3 velocity = MODEL_MATRIX[0].xyz;
	vec3 clock = MODEL_MATRIX[1].xyz;
	vec3 shape = MODEL_MATRIX[2].xyz;
	float age = now - clock.x;
	float t = age / max(clock.y, 0.001);
	if (t < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0); // 한 점으로 모아 그리지 않는다(POSITION을 쓰면 모든 꼭짓점이 그 값을 따른다).
	} else {
		float drag = max(shape.z, 0.01);
		float slowed = (1.0 - exp(-drag * age)) / drag;
		vec3 at = MODEL_MATRIX[3].xyz + velocity * slowed;
		at.y -= shape.y * (age - slowed) / drag;
		vec3 center = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		// 처음에 빨리, 나중에 천천히 부푼다.
		float size = mix(clock.z, shape.x, 1.0 - (1.0 - t) * (1.0 - t));
		float turn = fract(clock.x * 17.17 + at.x * 3.1) * TAU;
		vec2 corner = VERTEX.xy;
		if (INSTANCE_CUSTOM.z >= 100.0) {
			vec3 speed = velocity * exp(-drag * age) - vec3(0.0, shape.y * slowed, 0.0);
			vec2 way = (VIEW_MATRIX * vec4(speed, 0.0)).xy;
			turn = atan(way.y, way.x);
			corner.x *= INSTANCE_CUSTOM.z - 100.0;
		} else if (INSTANCE_CUSTOM.z <= -100.0) {
			turn = 0.0;
			corner.y += 0.46;
		} else {
			turn += INSTANCE_CUSTOM.z * age;
		}
		vec2 spread = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * corner;
		vec3 spot = center + vec3(spread * size, 0.0);
		// 화면에서의 자리와 크기는 그대로 두고 깊이만 당겨, 바닥과 벽에 칼로 자른 듯 박히지 않게 한다.
		float away = max(-center.z, 0.05);
		float near = max(away - size * PULL, away * 0.5);
		VERTEX = spot * (near / away);
#ifdef SOFT_EDGE
		edge = vec2(near, max(away - near, 0.01));
#else
		// 당긴 판을 바닥이 자르는 높이: 눈이 불빛보다 높은 만큼, 당긴 거리에 비례해 아래에 있다.
		float over = CAMERA_POSITION_WORLD.y - at.y;
		float cut = max(over, 0.0) * (away / near - 1.0);
		bool lit = size > LIGHT_SIZE && (INSTANCE_CUSTOM.x == LIGHT_CELLS[0]
			|| INSTANCE_CUSTOM.x == LIGHT_CELLS[1] || INSTANCE_CUSTOM.x == LIGHT_CELLS[2]);
		edge = lit ? vec2(max(cut, size * 0.3), (INV_VIEW_MATRIX * vec4(spread * size, 0.0, 0.0)).y)
			: vec2(1.0, 1.0);
#endif
		float frames = max(INSTANCE_CUSTOM.y, 1.0);
		float step_at = t * (frames - 1.0);
		float span = INSTANCE_CUSTOM.y < 0.5 ? 2.0 : 1.0;
		vec2 place = vec2(UV.x, UV.y);
		uv_now = cell_uv(INSTANCE_CUSTOM.x + floor(step_at), place, span);
		uv_next = cell_uv(INSTANCE_CUSTOM.x + min(floor(step_at) + 1.0, frames - 1.0), place, span);
		// 카메라를 뒤덮는 큰 판은 지운다.
		float clear = smoothstep(0.15, 0.25 + size * 0.75, away);
		float fade = 1.0 - smoothstep(0.55, 1.0, t);
		look = vec3(fract(step_at), COLOR.a * fade * clear, INSTANCE_CUSTOM.w * (1.0 - t * t * 0.7));
	}
}

// 닿는 자리를 푸는 정도: 1은 그대로, 0은 보이지 않는다.
float soften(vec2 uv, mat4 unproject) {
#ifdef SOFT_EDGE
	float depth = texture(scene_depth, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 at = unproject * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 at = unproject * vec4(uv * 2.0 - 1.0, depth, 1.0);
#endif
	return smoothstep(0.0, edge.y, -at.z / at.w - edge.x);
#else
	return smoothstep(-edge.x, 0.0, edge.y);
#endif
}

void fragment() {
	vec4 texel = mix(texture(atlas, uv_now), texture(atlas, uv_next), look.x);
	vec4 drawn = fx_color(texel, COLOR.rgb, look.y * soften(SCREEN_UV, INV_PROJECTION_MATRIX),
		look.z);
	// 연기가 섞이지 않은 불빛은 뒤를 가리는 대신 더한다(빛이 번져 보인다).
	float light = clamp(texel.g * abs(look.z) - texel.a, 0.0, 1.0);
	ALBEDO = drawn.rgb * drawn.a;
	ALPHA = drawn.a * (1.0 - 0.75 * light);
}
