extends Node3D
## 월드의 한 점에 붙는 글자(아군 이름, 나를 쓰러뜨린 적). 스스로는 그리지 않는다.
## 3D 글자는 3D 해상도를 낮추면(휴대폰) 뭉개져 읽을 수 없으므로 HUD가 UI 해상도로 그린다(world_labels.gd).

const GROUP := &"world_labels"

var text := ""
var color := Color.WHITE
## 글자 위에 붙는 아이콘(ui_style.gd의 이름). 있으면 크게 그린다.
var icon := ""
## 벽 뒤에 있어도 글자를 다 보일지. 아니면 작은 화살표만 남긴다.
var through := false
## 카메라에서 보이는지. world_labels.gd가 가끔 재어 적는다.
var seen := false


func _init() -> void:
	add_to_group(GROUP)
