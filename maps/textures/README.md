# 맵 텍스처

모두 [Poly Haven](https://polyhaven.com)의 CC0 텍스처(1K)다. 저작자 표시 의무는 없지만 출처를 남긴다.

| 파일 접두어 | 에셋 | 용도 |
|---|---|---|
| asphalt_02 | https://polyhaven.com/a/asphalt_02 | 바닥 |

`_diff` 색, `_nor` 노멀(OpenGL), `_arm` AO(R)·러프니스(G)·메탈릭(B).

추가:

| 파일 접두어 | 에셋 | 용도 |
|---|---|---|
| corrugated_iron_02 | https://polyhaven.com/a/corrugated_iron_02 | 경기장 밖 창고 건물 |

Compound 맵:

| 파일 접두어 | 에셋 | 용도 |
|---|---|---|
| dry_ground_01 | https://polyhaven.com/a/dry_ground_01 | 바닥(마른 흙) |
| yellow_plaster | https://polyhaven.com/a/yellow_plaster | 건물 벽 |
| red_brick_03 | https://polyhaven.com/a/red_brick_03 | 담 |
| concrete_slab_wall_02 | https://polyhaven.com/a/concrete_slab_wall_02 | Depot 콘크리트 벽(조립식 판) |

Outpost 맵:

| 파일 접두어 | 에셋 | 용도 |
|---|---|---|
| snow_02 | https://polyhaven.com/a/snow_02 | 바닥, 지붕과 담 위의 눈 |
| castle_wall_slates | https://polyhaven.com/a/castle_wall_slates | 돌담, 경기장 벽 |
| dark_planks | https://polyhaven.com/a/dark_planks | 통나무 막사, 장작더미 |
| box_profile_metal_sheet | https://polyhaven.com/a/box_profile_metal_sheet | 빨간 철판 창고 |

직접 만든 것(외부 소재 없음):

| 파일 접두어 | 만드는 법 | 용도 |
|---|---|---|
| container_paint | `python3 tools/asset_pipeline/make_container.py maps/textures/container_paint` | 칠한 골판 철판(컨테이너). `_arm`의 파랑은 메탈릭이 아니라 칠이 벗겨진 자리다 |
| rock_face | `python3 tools/asset_pipeline/make_rock.py maps/textures` | Outpost의 바위(기운 조각과 틈으로 지은 높이에서 색, 노멀, AO를 얻는다) |
| edge_trim.png | 블렌더로 깨뜨린 각재를 굽는다: `make_edge_trim.py` | 벽, 난간, 슬래브의 깨진 모서리(R, G 노멀, B 깨진 깊이) |
| spruce, palm, tree (.webp) | 가지와 잎을 세운 모델을 Cycles로 찍는다: `make_foliage.py` | 경기장 밖 나무의 그림(네모 두 장에 입힌다) |

Outpost의 바위와 눈 모델(`maps/outpost/outpost_ridge.glb`)도 직접 깎은 것이다: 배치 표의 충돌 상자를
`tools/asset_pipeline/dump_layout.gd`로 적고 `make_ridge.py`가 부피로 조각해 블렌더에서 줄인다.
바위 상자, 비탈, 돌담을 고치면 다시 깎는다(`tests/test_look.gd`가 어긋난 것을 잡는다).

엄폐물과 소품의 시트(`maps/props/cover_*`, `yard_*`, `goods_*`)는 `tools/asset_pipeline/make_*_sheet.py`가 만든다. 나무의 결은
dark_planks와 plywood(https://polyhaven.com/a/plywood, `tools/asset_pipeline/source`), 콘크리트의 살은 concrete_floor에서 가져온다.
