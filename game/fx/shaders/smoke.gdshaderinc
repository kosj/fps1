// 연막탄의 연기 한 덩이(game/fx/smoke_cloud.gd). 눌린 공을 시선이 얼마나 깊이 지나는지로 가리는 정도를
// 정하고, 구름무늬로 가장자리를 뜯어내 뭉게뭉게 보이게 한다. 밖에서는 공의 앞면에 그리고(veil 끔), 눈이 연기
// 속에 있을 때는 눈을 둘러싼 작은 공의 안쪽에 그린다(veil 켬): 손에 든 총은 보이고 그 너머만 가린다.
// 뒤에 있는 불꽃과 예광탄을 가리는 깊이는 smoke_core.gdshader가 적는다.
// SOFT_EDGE를 정하고 넣으면 벽과 만나는 자리를 풀어 그린다. 화면의 깊이를 읽어야 해서 저사양에서는 쓰지 않는다.

// 맵의 공기 중 물체가 받는 밝기(fx_common.gdshaderinc와 같은 값)와, 해가 있는 쪽.
global uniform vec3 air_light;
global uniform vec3 sun_back;
uniform sampler2D cloudy : filter_linear_mipmap, repeat_enable;
uniform vec3 center = vec3(0.0);
// 보이는 공의 반지름. 시선을 막는 공(smoke_field.gd)보다 크고, 그 사이가 옅은 가장자리다.
uniform float radius = 1.0;
// 높이가 반지름의 몇 배인지(smoke_field.gd의 FLATTEN)와, 바닥의 높이.
uniform float flatten = 0.75;
uniform float ground = -1000.0;
uniform float density = 1.0;
uniform float age = 0.0;
uniform bool veil = false;
#ifdef SOFT_EDGE
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
// 연기의 겉에서 이만큼(m) 안에 벽이나 바닥이 있으면 옅어져, 만나는 자리가 칼로 자른 듯 보이지 않는다.
// 옅은 가장자리(FRINGE)보다 얇아서, 시선을 막는 공 안에 선 사람은 여전히 보이지 않는다.
const float EDGE = 0.55;
#endif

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

#ifdef SOFT_EDGE
// 눈에서 그 화소의 물체까지의 거리(m).
float scene_distance(vec2 uv, mat4 unproject) {
	float depth = texture(scene_depth, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 at = unproject * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 at = unproject * vec4(uv * 2.0 - 1.0, depth, 1.0);
#endif
	return length(at.xyz / at.w);
}
#endif

void fragment() {
	if (FRONT_FACING == veil) {
		discard;
	}
	vec3 squash = vec3(1.0, 1.0 / flatten, 1.0);
	vec3 eye = (CAMERA_POSITION_WORLD - center) * squash;
	vec3 look = normalize(world - CAMERA_POSITION_WORLD);
	vec3 way = normalize(look * squash);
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
	float big = billow(at * 0.42, facing, age * 0.01);
	float small = billow(at * 1.1 + 0.37, facing, -age * 0.018);
	float puffs = smoothstep(0.22, 0.78, mix(big, small, 0.4));
	if (veil) {
		ALPHA = 1.0 - exp(-chord * density * mix(0.9, 2.2, puffs));
	} else {
		// 0은 스치는 곳, 1은 한가운데를 지나는 곳. 무늬가 옅은 데부터 뜯겨 나간다.
		float deep = room / (radius * radius);
		float solid = smoothstep(0.0, 0.42, deep * 1.25 - (1.0 - puffs) * 0.42);
		// 바닥과 만나는 선이 칼로 자른 듯 보이지 않게 한다.
		float height = CAMERA_POSITION_WORLD.y + look.y * distance(world, CAMERA_POSITION_WORLD)
			- ground;
		solid *= smoothstep(-0.1, 0.8, height + (puffs - 0.5) * 0.7);
#ifdef SOFT_EDGE
		float behind = scene_distance(SCREEN_UV, INV_PROJECTION_MATRIX)
			- distance(world, CAMERA_POSITION_WORLD);
		solid *= smoothstep(0.0, EDGE, behind);
#endif
		ALPHA = solid * smoothstep(0.0, 0.75, density + (puffs - 0.5) * 0.3 * density);
	}
	// 해가 드는 쪽이 밝고, 무늬의 해를 등진 비탈과 아래쪽은 어둡다.
	float lit = billow(at * 0.42 + sun_back * 0.07, facing, age * 0.01);
	float slope = clamp((big - lit) * 2.6, -0.32, 0.32);
	float day = 0.5 + 0.5 * dot(facing, sun_back);
	float shade = clamp(0.3 + day * 0.42 + at.y * 0.14 + (puffs - 0.5) * 0.3 + slope, 0.0, 1.0);
	vec3 color = air_light * mix(vec3(0.42, 0.44, 0.47), vec3(0.92, 0.92, 0.91), shade);
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(color, vec3(2.2));
}
