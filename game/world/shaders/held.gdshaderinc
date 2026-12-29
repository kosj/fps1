// 내 손에 든 것(총, 팔, 수류탄, 장식)이 함께 쓰는 것.
// - HELD_DEPTH: vertex()에서 Z_CLIP_SCALE에 넣는다. 깊이만 눈앞으로 눌러, 벽에 붙어 서도 긴 총열이 벽 속에 묻히지
//   않는다. 손에 든 것끼리의 앞뒤는 그대로다. 셰이더를 쓰지 않는 것은 game/weapons/held_depth.gd가 맞춘다.

const float HELD_DEPTH = 0.2;
