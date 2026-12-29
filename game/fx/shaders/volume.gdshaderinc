// 유체로 푼 연기와 불(tools/asset_pipeline/fx_sims.py, fx_light.py)의 한 조각. fx_hub.gd volume()이
// 뿌리고, 멀티메시 하나라 그리기 호출은 한 번이다. 그림에는 색이 아니라 "어느 쪽에서 비추면 얼마나 밝은지"가 있어,
// 그 맵의 해와 하늘이 비추는 쪽에서 밝아지고 그늘에 들면 어두워진다.
//   R, B 빛을 받는 쪽(오른쪽, 위), G 밝기(폭발 그림은 HEAT_TO 위가 밝기, 아래가 열이고 0이 가장 뜨겁다), A 가리는 정도
// 장면과 장면 사이는 두 장을 흐름(flow: 다음 장면까지 무늬가 옮겨 가는 거리)만큼 밀어 섞어 이어 붙인다.
//   인스턴스의 행렬: 0열 속도, 1열 (태어난 시각, 수명, 처음 크기), 2열 (끝 크기, 중력, 공기 저항), 3열 자리
//   COLOR 색과 가림, INSTANCE_CUSTOM (그림 * 100 + 첫 칸, 장면 수, 자세, 열의 세기)
//   자세: 돌리는 빠르기, -100 이하 바닥에 세우기(-200은 좌우를 뒤집어), 100 이상 속도 방향으로 세우기(200은 뒤집어).
// 저사양은 해 그림자를 거칠게 재고, 화면의 깊이와 흐름을 읽지 않는다.

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D smoke_sheet : filter_linear, repeat_disable;
uniform sampler2D blast_sheet : filter_linear, repeat_disable;
uniform float now = 0.0;
// 해와 하늘이 흰 물체에 주는 빛(선형). fx_hub.gd가 맵이 바뀔 때 채운다.
uniform vec3 sun_tint = vec3(1.6, 1.5, 1.3);
uniform vec3 sky_tint = vec3(0.5, 0.55, 0.62);
#ifdef SOFT_EDGE
uniform sampler2D flow_sheet : filter_linear, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
#endif

const vec2 SMOKE_CELLS = vec2(8.0, 8.0);
const vec2 BLAST_CELLS = vec2(8.0, 6.0);
// 흐름 그림: 위에 연기(8x8), 아래에 폭발(8x6).
const vec2 FLOW_CELLS = vec2(8.0, 14.0);
const float FLOW_REACH = 0.25;
const float HEAT_TO = 0.40;
// 장면이 처음에 촘촘한 정도(fx_sims.py frame_time의 bend)와, 고르게 이어지는 칸(연기 덩이, 실연기).
const float PACE = 1.7;
// 바닥에 선 그림에서 바닥의 높이(fx_light.py GROUND).
const float GROUND = 0.06;
const float PULL = 0.22;

varying vec2 place;
varying flat vec4 cells; // 이번 장면과 다음 장면의 칸(가로, 세로)
varying flat vec4 look; // 섞는 비율, 가림, 열의 세기, 폭발 그림인지
varying flat vec3 key; // 그림에서 본 해의 방향
varying flat vec3 direct; // 해와 폭발 빛
varying flat vec3 around; // 하늘과 튕긴 빛
varying flat float soot;
varying flat float fresh; // 아직 불이 남아 있는 때(1)인지
varying float close; // 판의 깊이
varying flat float melt; // 닿는 자리가 풀리는 두께

void vertex() {
	vec3 velocity = MODEL_MATRIX[0].xyz;
	vec3 clock = MODEL_MATRIX[1].xyz;
	vec3 shape = MODEL_MATRIX[2].xyz;
	float age = now - clock.x;
	float t = age / max(clock.y, 0.001);
	if (t < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0); // 한 점으로 모아 그리지 않는다.
	} else {
		bool big = INSTANCE_CUSTOM.x >= 100.0;
		float first = mod(INSTANCE_CUSTOM.x, 100.0);
		bool steady = !big && (first < 16.0 || first >= 48.0);
		float phase = steady ? t : pow(t, 1.0 / PACE);
		float drag = max(shape.z, 0.01);
		float slowed = (1.0 - exp(-drag * age)) / drag;
		vec3 at = MODEL_MATRIX[3].xyz + velocity * slowed;
		at.y -= shape.y * (age - slowed) / drag;
		vec3 center = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		float size = mix(clock.z, shape.x, 1.0 - (1.0 - phase) * (1.0 - phase));
		vec2 corner = VERTEX.xy;
		float pose = INSTANCE_CUSTOM.z;
		float turn = 0.0;
		float mirror = 1.0;
		if (pose >= 100.0) {
			vec2 way = (VIEW_MATRIX * vec4(velocity, 0.0)).xy;
			turn = atan(way.y, way.x) - PI * 0.5;
			corner.y += 0.5 - GROUND;
			mirror = pose >= 200.0 ? -1.0 : 1.0;
		} else if (pose <= -100.0) {
			corner.y += 0.5 - GROUND;
			mirror = pose <= -200.0 ? -1.0 : 1.0;
		} else {
			turn = fract(clock.x * 17.17 + MODEL_MATRIX[3].x * 3.1) * TAU + pose * age;
		}
		vec2 right = vec2(cos(turn), sin(turn));
		vec2 up = vec2(-right.y, right.x);
		vec3 spot = center + vec3((right * corner.x + up * corner.y) * size, 0.0);
		float away = max(-center.z, 0.05);
		float near = max(away - size * PULL, away * 0.6);
		VERTEX = spot * (near / away);
		close = near;
		melt = max(away - near, 0.03);

		float frames = max(INSTANCE_CUSTOM.y, 1.0);
		float step_at = phase * (frames - 1.0);
		vec2 grid = big ? BLAST_CELLS : SMOKE_CELLS;
		float one = first + floor(step_at);
		float two = first + min(floor(step_at) + 1.0, frames - 1.0);
		cells = vec4(mod(one, grid.x), floor(one / grid.x), mod(two, grid.x), floor(two / grid.x));
		place = vec2(mirror > 0.0 ? UV.x : 1.0 - UV.x, UV.y);
		// 카메라를 뒤덮는 큰 판은 지운다.
		float clear = smoothstep(0.12, 0.2 + size * 0.55, away);
		float fade = smoothstep(0.0, 0.03, t) * (1.0 - smoothstep(0.6, 1.0, t));
		soot = mix(0.30, 1.0, smoothstep(0.10, 0.75, phase));
		fresh = first < 32.0 ? 1.0 - smoothstep(0.24, 0.36, phase) : 0.0;
		if (first >= 32.0) {
			soot = 1.0; // 흙기둥은 처음부터 흙빛이다.
		}
		look = vec4(fract(step_at), COLOR.a * (big ? 1.0 - smoothstep(0.75, 1.0, t) : fade) * clear,
			INSTANCE_CUSTOM.w, big ? 1.0 : 0.0);

		// 빛은 조각의 가운데에서 한 번만 잰다.
		vec3 middle = at + vec3(0.0, pose <= -100.0 ? size * 0.4 : 0.05, 0.0);
		vec3 baked = baked_light(middle, vec3(0.0, 1.0, 0.0));
		vec3 toward = (VIEW_MATRIX * vec4(sun_back, 0.0)).xyz;
		key = vec3(dot(toward.xy, right) * mirror, dot(toward.xy, up), toward.z);
		direct = sun_tint * sun_visibility(middle, sun_back, false);
		around = sky_tint * (0.35 + 0.65 * baked.x) + bounce_light * baked.y * 0.5
			+ blast_on(middle, vec3(0.0, 1.0, 0.0)) * 0.35;
		COLOR.rgb = linear_from_srgb(COLOR.rgb);
	}
}

vec4 cell_texel(vec2 cell, vec2 at) {
	vec2 inner = clamp(at, 0.006, 0.994);
	return look.w > 0.5 ? texture(blast_sheet, (cell + inner) / BLAST_CELLS)
		: texture(smoke_sheet, (cell + inner) / SMOKE_CELLS);
}

#ifdef SOFT_EDGE
float soften(vec2 uv, mat4 unproject) {
	float depth = texture(scene_depth, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 at = unproject * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 at = unproject * vec4(uv * 2.0 - 1.0, depth, 1.0);
#endif
	return smoothstep(0.0, melt, -at.z / at.w - close);
}
#endif

// 식어 가는 불의 색(선형): 검붉은 색, 주황, 노랑, 흰빛.
vec3 burning(float heat) {
	vec3 color = mix(vec3(0.30, 0.035, 0.005), vec3(1.0, 0.20, 0.025), smoothstep(0.0, 0.40, heat));
	color = mix(color, vec3(3.0, 1.25, 0.26), smoothstep(0.36, 0.68, heat));
	return mix(color, vec3(5.5, 4.4, 2.6), smoothstep(0.64, 0.96, heat));
}

void fragment() {
#ifdef SOFT_EDGE
	vec2 row = vec2(cells.x, cells.y + (look.w > 0.5 ? 8.0 : 0.0));
	vec2 drift = (texture(flow_sheet, (row + clamp(place, 0.03, 0.97)) / FLOW_CELLS).rg * 2.0
		- 1.0) * FLOW_REACH;
	vec4 texel = mix(cell_texel(cells.xy, place - drift * look.x),
		cell_texel(cells.zw, place + drift * (1.0 - look.x)), look.x);
	float seen = look.y * soften(SCREEN_UV, INV_PROJECTION_MATRIX);
#else
	vec4 texel = mix(cell_texel(cells.xy, place), cell_texel(cells.zw, place), look.x);
	float seen = look.y;
#endif
	vec2 side = texel.rb * 2.0 - 1.0;
	float mean = texel.g;
	float heat = 0.0;
	float ember = 0.0;
	if (look.w > 0.5 && look.z > 0.0) { // 열의 세기가 0인 흙기둥은 G가 그대로 밝기다.
		mean = max(texel.g - HEAT_TO, 0.0) / (1.0 - HEAT_TO);
		heat = clamp(1.0 - texel.g / HEAT_TO, 0.0, 1.0);
		// 불과 맞닿은 그을음은 불빛에 물들어 검붉다.
		ember = fresh * (1.0 - smoothstep(0.0, 0.42, mean));
		mean = max(mean, 0.14 * fresh);
	}
	// 해를 마주 보면 앞면이 밝고, 해를 등지면 두꺼운 속은 어둡고 얇은 가장자리만 비친다.
	float facing = 1.0 + 1.15 * dot(side, key.xy) + key.z * 0.55 * texel.a
		+ max(-key.z, 0.0) * 0.8 * (1.0 - texel.a);
	vec3 light = direct * mean * max(facing, 0.05) + around * mean * (1.0 + 0.45 * side.y);
	// 폭발의 연기는 그을음으로 검게 시작해 흩어지며 잿빛이 된다.
	vec3 color = COLOR.rgb * light * mix(1.0, soot, look.w);
	color += vec3(0.30, 0.040, 0.006) * ember;
	float hot = heat * look.z;
	color = color * (1.0 - smoothstep(0.0, 0.25, hot)) + burning(min(hot, 1.0)) * smoothstep(0.0, 0.10, hot);
	color = shown(color);
	float cover = clamp(texel.a * seen, 0.0, 1.0);
	ALBEDO = color * cover;
	ALPHA = cover * (1.0 - 0.35 * smoothstep(0.55, 1.0, hot));
}
