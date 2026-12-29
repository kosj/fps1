extends RefCounted
## 동시에 낼 수 있는 소리의 자리를 나눈다. 자리가 모자라면 덜 중요한 소리, 그 가운데 가장 작아진 소리를
## 끊는다. 폭발과 스치는 총알이 가장 중요하고, 적의 발소리, 가까운 총소리, 우리 편, 먼 총소리, 탄착음이
## 그 뒤다(sound_table.gd의 RANK_*). 한 사람이 연사로 자리를 다 차지하지 못하게 사람마다도 한도를 둔다.
## 고르는 일(choose)은 노드를 모르는 순수 계산이라 단위 테스트한다(tests/test_voice_pool.gd).

const DROP := -2
const NEW := -1
## 소리가 끝날 때까지 이만큼(dB) 작아지는 것으로 본다. 거의 끝난 소리부터 끊으려는 어림값이다.
const FADE := 45.0
## 한 사람이 같은 종류로 동시에 낼 수 있는 수. 적지 않은 종류는 한도가 없다.
const CAPS := {"shot": 3, "far": 3, "room": 1, "reload": 2, "casing": 2, "mouth": 1}
## 좌우를 이보다 세게 벌린다(1이면 오른쪽 끝의 소리도 왼쪽 귀에 6 dB 작게만 들린다).
const PANNING := 1.5

var limit := 32
## 한도 때문에 끊거나 내지 않은 소리의 수(중요도마다). 테스트와 녹음 도구가 본다.
var stolen := {}

var _voices: Array[AudioStreamPlayer3D] = []
## 자리마다 [중요도, 낸 사람, 종류, 귀에서의 dB, 시작한 때(ms), 길이(ms)].
var _notes: Array[Array] = []


func _init(count: int) -> void:
	limit = count


## 소리 하나를 낼 자리. 더 중요한 소리로 꽉 찼으면 null이고, 그 소리는 내지 않는다.
## note는 [중요도, 낸 사람, 종류, 귀에서의 dB].
func take(tree: SceneTree, note: Array, seconds: float) -> AudioStreamPlayer3D:
	_forget_freed()
	var now := Time.get_ticks_msec()
	var busy: Array[Array] = []
	var places: Array[int] = []
	for index in _voices.size():
		if _voices[index].playing:
			var row: Array = _notes[index]
			busy.append([row[0], row[1], row[2], row[3] - faded(now - row[4], row[5])])
			places.append(index)
	var found := choose(busy, limit, note)
	if found == DROP:
		_count(int(note[0]))
		return null
	var place := places[found] if found >= 0 else _resting()
	if found >= 0:
		_count(int(_notes[place][0]))
		_voices[place].stop()
	_notes[place] = [note[0], note[1], note[2], note[3], now, maxf(seconds, 0.05) * 1000.0]
	if not _voices[place].is_inside_tree():
		tree.root.add_child(_voices[place])
	return _voices[place]


## 끊을 소리의 차례. 빈자리가 있으면 NEW, 새 소리가 가장 덜 중요하면 DROP.
## busy의 줄은 note와 같은 모양이고 dB는 지금의 크기다.
static func choose(busy: Array[Array], most: int, note: Array) -> int:
	var own := 0
	var oldest := NEW
	var least := NEW
	for index in busy.size():
		var row: Array = busy[index]
		if row[1] == note[1] and row[2] == note[2]:
			own += 1
			if oldest < 0 or row[3] < busy[oldest][3]:
				oldest = index
		if least < 0 or row[0] < busy[least][0] or (row[0] == busy[least][0] and row[3] < busy[least][3]):
			least = index
	if own >= int(CAPS.get(note[2], most)):
		return oldest
	if busy.size() < most:
		return NEW
	var kept: Array = busy[least]
	if kept[0] > note[0] or (kept[0] == note[0] and kept[3] > note[3]):
		return DROP
	return least


static func faded(age: float, length: float) -> float:
	return FADE * clampf(age / length, 0.0, 1.0)


## 지금 나고 있는 소리의 수.
func playing() -> int:
	var count := 0
	for voice in _voices:
		if is_instance_valid(voice) and voice.playing:
			count += 1
	return count


func _resting() -> int:
	for index in _voices.size():
		if not _voices[index].playing:
			return index
	var voice := AudioStreamPlayer3D.new()
	voice.panning_strength = PANNING
	voice.attenuation_filter_db = -24.0
	_voices.append(voice)
	_notes.append([])
	return _voices.size() - 1


func _forget_freed() -> void:
	for index in range(_voices.size() - 1, -1, -1):
		if not is_instance_valid(_voices[index]):
			_voices.remove_at(index)
			_notes.remove_at(index)


func _count(rank: int) -> void:
	stolen[rank] = int(stolen.get(rank, 0)) + 1
