shader_type canvas_item;
// 장비 화면의 위장 견본(camo_row.gd). 무늬는 총과 같은 식으로 그린다.
#include "res://game/world/shaders/camo.gdshaderinc"

uniform float shade = 1.0;

void fragment() {
	// 견본 한 칸이 총 옆면의 16 x 11cm를 보여 준다.
	vec3 color = camo_color(UV * vec2(0.16, 0.11) + 0.3);
	// 금과 크롬은 비스듬한 빛 한 줄로 쇠처럼 보이게 한다.
	float glint = smoothstep(0.16, 0.0, abs(UV.x + UV.y * 0.5 - 0.75)) * camo_metal * 0.5;
	COLOR = vec4((color + glint) * shade * (0.9 + camo_rough * 0.1), 1.0);
}
