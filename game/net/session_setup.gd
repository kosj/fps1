extends RefCounted
## 세션을 시작할 때 한 번 하는 일 가운데 세션의 상태와 무관한 것: 창과 프레임 관리, 고른 총, 경험치와 아나운서.

const LaunchArgs := preload("res://game/core/launch_args.gd")
const TeamRadio := preload("res://game/net/team_radio.gd")
const FrameGovernor := preload("res://game/core/frame_governor.gd")
const Options := preload("res://game/core/options.gd")
const Settings := preload("res://game/core/settings.gd")
const Progression := preload("res://game/core/progression.gd")
const Armory := preload("res://game/weapons/armory.gd")
const GunModels := preload("res://game/weapons/gun_models.gd")
const XpTracker := preload("res://game/match/xp_tracker.gd")
const Announcer := preload("res://game/audio/announcer.gd")


## 팀 신호(team_radio.gd)를 붙이고, 창의 크기에 화면 배율을 맞추고, 기기가 벅차하면 strained를 부르게 한다. 총 모델도 미리 읽어 둔다.
static func open(session: Node, strained: Callable) -> void:
	var window := session.get_tree().root
	Settings.apply_ui_scale(window)
	Options.apply_frame_rate()
	var rescale := Settings.apply_ui_scale.bind(window)
	if not window.size_changed.is_connected(rescale):
		window.size_changed.connect(rescale)
	var governor := FrameGovernor.new()
	governor.strained.connect(strained)
	session.add_child(governor)
	# 서버와 클라이언트에서 같은 이름으로 같은 자리에 있어야 RPC가 통한다.
	session.add_child(TeamRadio.new())
	if DisplayServer.get_name() != "headless":
		GunModels.warm_up(Armory.WEAPONS.map(func(gun: Resource) -> String: return gun.model_path))


## 고른 주무기와 부착물(로드아웃 코드). 테스트용 스크립트 봇(--bot)은 설정 대신 --primary와
## --build(부착물 빌드 코드), --kit(장비 코드)을 쓴다. 사람은 레벨이 모자라 잠긴 총을 고를 수 없다.
static func loadout(args: Dictionary) -> int:
	if args.has("bot"):
		return Armory.Attachments.pack(
			int(args.get("primary", 0)), int(args.get("build", 0)), int(args.get("kit", 0)))
	var saved := int(Settings.read(Settings.PRIMARY, Armory.DEFAULT_PRIMARY))
	return Progression.allowed_code(
		Armory.Attachments.saved_code(saved), Armory.DEFAULT_PRIMARY)


## 경험치와 아나운서(연습장 제외). 테스트용 스크립트 봇과 화면 없는 실행은 경험치를 세기만 하고
## 저장하지 않으며 아나운서도 없다.
static func start_xp(session: Node, view, local, args: Dictionary) -> void:
	if local == null:
		return
	var keep := not args.has("bot") and DisplayServer.get_name() != "headless"
	view.xp = XpTracker.new(local.hud, keep)
	if keep:
		view.announcer = Announcer.new()
		session.add_child(view.announcer)
