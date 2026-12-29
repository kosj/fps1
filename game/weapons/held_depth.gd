extends RefCounted
## 손에 든 것을 세상보다 앞에 그린다: 깊이만 눈앞으로 눌러, 벽에 붙어 서도 긴 총열과 손이 벽 속에 묻히지 않는다.
## 총과 팔의 셰이더는 스스로 누르고(shaders/held.gdshaderinc), 여기서는 나머지 재질(탄피, 수류탄, 장식, 조준경
## 유리, 총구 화염)을 맞춘다. 하나라도 빠지면 그것만 총 뒤로 숨어 보이지 않는다.

## shaders/held.gdshaderinc의 HELD_DEPTH와 같은 값이어야 앞뒤가 맞는다.
const SCALE := 0.2


static func apply(material: Material) -> void:
	if material is BaseMaterial3D:
		(material as BaseMaterial3D).use_z_clip_scale = true
		(material as BaseMaterial3D).z_clip_scale = SCALE
	elif material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter("held", SCALE)
