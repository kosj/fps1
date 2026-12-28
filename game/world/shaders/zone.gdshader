shader_type spatial;
// 거점의 고리(game/match/zone_marker.gd). 바닥에는 테두리와 눈금만 긋고 안쪽은 비워 두어 바닥의 무늬와
// 그림자가 보인다. 점령이 진행되면 그만큼의 호가 밝고 굵어지고, 둘레의 띠가 위로 옅게 피어오른다.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color = vec3(0.7);
uniform float progress = 0.0;
uniform float radius = 4.0;
uniform float rise = 1.1;

varying vec3 at;
varying float wall;

void vertex() {
	at = VERTEX;
	wall = COLOR.r;
}

void fragment() {
	// 12시 방향에서 시계 방향으로 0~1.
	float turn = fract(atan(at.x, -at.z) / TAU);
	float lit = progress <= 0.0 ? 0.0 : 1.0 - step(progress, turn);
	float alpha;
	if (wall > 0.5) {
		float up = clamp(1.0 - at.y / rise, 0.0, 1.0);
		alpha = up * up * mix(0.16, 0.42, lit);
	} else {
		float away = length(at.xz);
		float soft = fwidth(away) + 0.01;
		float band = mix(0.14, 0.26, lit);
		float edge = smoothstep(radius - band - soft, radius - band + soft, away)
			* (1.0 - smoothstep(radius - soft, radius + soft, away));
		// 안쪽으로 옅어지는 빛과, 바닥에 비치는 아주 옅은 색.
		float inner = smoothstep(radius - 1.1, radius, away) * step(away, radius);
		alpha = edge * mix(0.75, 0.95, lit) + inner * inner * mix(0.12, 0.26, lit)
			+ 0.05 * step(away, radius);
		// 점령하는 동안 안쪽을 도는 눈금.
		if (progress > 0.0 && progress < 1.0) {
			float mark = abs(fract(turn * 24.0 - TIME * 0.6) - 0.5) * 2.0;
			alpha += smoothstep(0.62, 0.72, mark) * smoothstep(radius - 0.62, radius - 0.58, away)
				* (1.0 - smoothstep(radius - 0.42, radius - 0.38, away)) * 0.6;
		}
	}
	vec3 shown = color * mix(1.0, 1.25, lit);
	ALBEDO = OUTPUT_IS_SRGB ? shown : pow(shown, vec3(2.2));
	ALPHA = clamp(alpha, 0.0, 0.95);
}
