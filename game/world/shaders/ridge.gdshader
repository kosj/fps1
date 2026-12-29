shader_type spatial;
// 지평선의 산줄기: 정점 색(능선의 밝고 어두운 면, 눈)에 비탈을 따라 내려오는 바위 결을 얹는다.
// UV는 (둘레, 능선에서 바닥까지)라 결이 비탈 아래로 길게 늘어난다. 안개는 색에 이미 들어 있다.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D grunge : filter_linear_mipmap, repeat_enable;

void fragment() {
	float broad = texture(grunge, vec2(UV.x + UV.y * 0.35, UV.y) * vec2(0.55, 0.8)).r;
	float fine = texture(grunge, vec2(UV.x - UV.y * 0.5, UV.y) * vec2(2.3, 2.6)).g;
	ALBEDO = painted_color(COLOR.rgb * (0.83 + 0.16 * broad + 0.18 * fine));
}
