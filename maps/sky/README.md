# 하늘

Poly Haven의 CC0 HDRI(구름만 있는 "puresky")를 2K로 받아 ACES 근사로 톤매핑한 2048x1024 파노라마.
아래쪽 반구는 거울에 비친 하늘 대신 지평선 색에서 땅 색으로 내려가는 그라데이션으로 바꿨다.

| 파일 | 원본 | 노출, 색조 | 사진 속 해(u, v) |
|---|---|---|---|
| depot_sky.jpg | https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky | 0.9 | (0.5947, 0.2334), 고도 48도 |
| compound_sky.jpg | https://polyhaven.com/a/table_mountain_2_puresky | 2.2, 따뜻하게(1.12, 0.95, 0.78) | (0.6377, 0.4590), 고도 7도 |
| outpost_sky.jpg | https://polyhaven.com/a/kloofendal_28d_misty_puresky | 0.35, 차갑게(0.95, 0.98, 1.05), 땅 색 200,205,214 | (0.4700, 0.3413), 고도 29도 |
| harbor_sky.jpg | https://polyhaven.com/a/overcast_soil_puresky | 0.35, 살짝 차갑게(0.98, 1.0, 1.04), 땅 색 98,104,112 | (0.4690, 0.3081), 고도 34.5도(맵은 30도로 낮춤) |
| refinery_sky.jpg | https://polyhaven.com/a/industrial_sunset_02_puresky | 0.7, 따뜻하게(1.08, 0.98, 0.88), 땅 색 112,104,96 | (0.5999, 0.4450)(찍힌 해를 지우고 새로 그린 자리), 조명은 24도 |

맵 스크립트가 maps/dressing.gd의 use_sky로 사진 속 해의 방위에 태양 조명을 맞춘다.

만들기(2K .hdr를 받아서): `python3 tools/asset_pipeline/make_sky.py <hdr> maps/sky/<이름>_sky.jpg --exposure <노출> --tint r,g,b --ground r,g,b`.
해 자리와 고도를 출력하므로 그대로 맵 스크립트의 SKY_SUN에 넣는다.

## 화면의 톤에 맞추기

위에서 만든 사진은 이미 톤매핑을 마친 것인데 게임이 ACES로 한 번 더 눌러, 구름이 뿌옇게 떴다.
`tools/asset_pipeline/grade_sky.py <원본 폴더> maps/sky`가 맵의 노출과 커브를 거꾸로 풀고, 지평선의 띠를 안개 색으로
녹이고, refinery의 노랗게 찍힌 해를 흰 해로 바꾸고, outpost의 민짜 안개 하늘에 구름 결을 얹는다. 원본은 git 기록
b4df311의 `maps/sky`다. 맵의 `tonemap_exposure`를 바꾸면 다시 돌리고, 출력하는 fog 값을 맵 씬의
`fog_light_color`에 적는다.

## 먼 경치

`<맵>_far.webp`는 지평선에 둘러선 산, 숲, 도시의 띠다. `tools/asset_pipeline/make_backdrop.py`가 물에 깎인 지형을 셈해
맵의 해 방향으로 그린다(외부 소재 없음). 게임은 `maps/dressing.gd`의 `add_far_view`로 원통에 입힌다.
