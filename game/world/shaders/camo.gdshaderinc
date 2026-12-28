// 총의 위장 무늬(game/core/weapon_mastery.gd의 CAMOS). 텍스처 없이 모델 좌표(m)로 그려, 총마다 따로 구울
// 필요가 없고 받을 파일도 늘지 않는다. 무늬 번호는 GunLook.PATTERNS의 차례와 같다.

uniform int camo = 0;
uniform vec3 camo_base : source_color;
uniform vec3 camo_second : source_color;
uniform vec3 camo_accent : source_color;
uniform float camo_metal = 0.0;
uniform float camo_rough = 0.7;

float camo_hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

// 물결로 섞은 얼룩의 높이(-1에서 1쯤).
float camo_blob(vec2 at) {
	return 0.5 * sin(at.x + 1.7 * sin(at.y * 0.9 + 0.6)) + 0.5 * sin(at.y * 1.3 + 1.4 * sin(at.x * 0.7));
}

// at은 총 옆면의 좌표(m, x가 총열 방향).
vec3 camo_color(vec2 at) {
	if (camo == 2) {
		// 각진 조각: 기운 칸을 대각선으로 나눈다.
		vec2 grid = mat2(vec2(0.94, 0.34), vec2(-0.5, 0.87)) * at * vec2(17.0, 26.0);
		vec2 cell = floor(grid);
		float half_cell = step(1.0, fract(grid.x) + fract(grid.y));
		float pick = camo_hash(cell + half_cell * 17.0);
		return pick < 0.5 ? camo_base : (pick < 0.82 ? camo_second : camo_accent);
	}
	if (camo == 3) {
		// 호랑이 줄: 위에서 아래로 가늘어지는 줄.
		float bend = 0.9 * sin(at.y * 60.0) + 0.5 * sin(at.y * 23.0 + at.x * 9.0);
		float line = sin(at.x * 78.0 + bend);
		return line > 0.35 ? camo_second : (line < -0.9 ? camo_accent : camo_base);
	}
	if (camo == 4) {
		// 네모 점: 큰 얼룩의 가장자리를 잔 칸으로 부순다.
		vec2 cell = floor(at * 170.0);
		float height = camo_blob(cell * 0.19) + (camo_hash(cell) - 0.5) * 0.7;
		return height > 0.32 ? camo_second : (height < -0.42 ? camo_accent : camo_base);
	}
	if (camo == 5) {
		float low = camo_blob(at * vec2(26.0, 44.0));
		float high = camo_blob(at.yx * vec2(52.0, 34.0) + 3.7);
		return high > 0.48 ? camo_accent : (low > 0.08 ? camo_second : camo_base);
	}
	if (camo == 6) {
		// 육각형: 테두리는 둘째 색, 몇 칸은 강조 색.
		vec2 grid = at * 62.0;
		vec2 step_size = vec2(1.0, 1.7320508);
		vec2 a = mod(grid, step_size) - step_size * 0.5;
		vec2 b = mod(grid - step_size * 0.5, step_size) - step_size * 0.5;
		vec2 near = dot(a, a) < dot(b, b) ? a : b;
		vec2 cell = grid - near;
		vec2 corner = abs(near);
		float edge = max(corner.x, dot(corner, vec2(0.5, 0.8660254)));
		if (edge > 0.43) {
			return camo_second;
		}
		return camo_hash(floor(cell * 4.0 + 0.5)) > 0.86 ? camo_accent * 0.7 : camo_base;
	}
	return camo_base;
}
