// 바람에 움직이는 장식의 정점 움직임(game/world/breeze.gd). 정점마다 두 값이 들어온다.
// hold: xyz 매단 점(천은 물결이 달리는 방향), w 움직임의 종류(정수) + 저마다 다른 때(소수).
// how: 종류마다 다르다. 흔들림 [각도, 빠르기], 회전 [-, 빠르기], 천 [폭 m, 빠르기, 물결 수, 움직이는 몫],
// 나무 [폭 m, 빠르기], 새 [도는 반지름, 도는 빠르기, 날갯짓 빠르기, 날개 끝의 몫].

const float SWING = 1.0;
const float SPIN = 2.0;
const float CLOTH = 3.0;
const float TREE = 4.0;
const float BIRD = 5.0;
const vec3 WIND = vec3(0.93, 0.0, 0.37);

mat3 about_y(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c));
}

void stir(inout vec3 at, inout vec3 normal, vec4 hold, vec4 how, float time) {
	float kind = floor(hold.w);
	float phase = fract(hold.w) * TAU;
	float t = time * how.y + phase;
	// 바람은 고르지 않다: 천천히 세졌다 잦아든다.
	float gust = 0.7 + 0.3 * sin(time * 0.37 + phase) * sin(time * 0.23 + 1.0);
	if (kind == SWING) {
		float a = how.x * (0.7 * sin(t) + 0.3 * sin(t * 1.61 + 1.3)) * gust;
		float b = how.x * 0.55 * cos(t * 0.87) * gust;
		mat3 turn = mat3(vec3(cos(a), sin(a), 0.0), vec3(-sin(a), cos(a), 0.0), vec3(0.0, 0.0, 1.0))
			* mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(b), sin(b)), vec3(0.0, -sin(b), cos(b)));
		at = hold.xyz + turn * (at - hold.xyz);
		normal = turn * normal;
	} else if (kind == SPIN) {
		mat3 turn = about_y(t);
		at = hold.xyz + turn * (at - hold.xyz);
		normal = turn * normal;
	} else if (kind == CLOTH) {
		float run = dot(at, hold.xyz) * how.z;
		float reach = how.x * how.w * gust;
		at += normal * reach * (0.65 * sin(t - run) + 0.35 * sin(t * 1.63 - run * 1.9 + 1.0));
		normal = normalize(normal + hold.xyz * reach * how.z * 0.9 * cos(t - run));
	} else if (kind == TREE) {
		float tall = max(at.y - hold.y, 0.0) * 0.1;
		float lean = 0.5 + 0.5 * sin(t) + 0.2 * sin(t * 2.3 + dot(at.xz, vec2(0.9, 0.7)));
		at += WIND * (how.x * tall * tall * lean * gust);
		at.y += 0.25 * how.x * tall * tall * sin(t * 2.1 + dot(at.xz, vec2(1.3, 1.1)));
	} else if (kind == BIRD) {
		vec3 local = at - hold.xyz;
		float beat = sin(time * how.z + phase * 5.0) * smoothstep(-0.1, 0.5, sin(time * 0.5 + phase * 3.0));
		local.y += how.w * (0.22 + 0.5 * beat);
		mat3 turn = about_y(-t);
		// 도는 쪽으로 몸을 기울인다.
		local.y -= local.x * 0.3;
		at = hold.xyz + turn * (vec3(how.x, 1.5 * sin(time * 0.21 + phase), 0.0) + local);
		normal = vec3(0.0, 1.0, 0.0);
	}
}
