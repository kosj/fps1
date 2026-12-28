# 맵 텍스처

모두 [Poly Haven](https://polyhaven.com)의 CC0 텍스처(1K)다. 저작자 표시 의무는 없지만 출처를 남긴다.

| 파일 접두어 | 에셋 | 용도 |
|---|---|---|
| asphalt_02 | https://polyhaven.com/a/asphalt_02 | 바닥 |
| cracked_concrete_wall | https://polyhaven.com/a/cracked_concrete_wall | 벽 |
| container_side | https://polyhaven.com/a/container_side | 높은 엄폐물(컨테이너) |
| plywood | https://polyhaven.com/a/plywood | 낮은 엄폐물(나무 상자) |

`_diff` 색, `_nor` 노멀(OpenGL), `_arm` AO(R)·러프니스(G)·메탈릭(B).

추가:

| 파일 접두어 | 에셋 | 용도 |
|---|---|---|
| corrugated_iron_02 | https://polyhaven.com/a/corrugated_iron_02 | 경기장 밖 창고 건물 |
| container_grey | container_side의 색 텍스처를 회색으로 바꾼 것 | 컨테이너 색 변형(초록·파랑·녹슨 빨강)의 바탕 |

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
| rock_face | `python3 tools/asset_pipeline/make_rock.py maps/textures` | Outpost의 바위 |
