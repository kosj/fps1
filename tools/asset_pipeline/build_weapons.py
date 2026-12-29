"""총기 8종(주무기 6, 보조 무기 2), 칼과 부착물 묶음(attachments)을 코드로 모델링해 GLB로 내보낸다.

python tools/asset_pipeline/build_weapons.py -- <out_dir> [--work <폴더>] [--repaint]
    [--preview <png_dir>] [--icons <png_dir>]      (bpy, numpy, scipy, Pillow. 또는 blender -b --python)
환경 변수 ONLY=<이름>이면 그 총만 만든다(쉼표로 여럿, 예: ONLY=rifle_vk7,dmr_dr8). FAST=1이면 굽지 않고
미리보기만 그린다. SIZE는 텍스처 크기(기본 1024). --work에는 구운 지도와 장면이 남고, --repaint는 그것으로
색만 다시 칠한다(gun_paint.py를 고쳤을 때. 한 자루에 십몇 초).

--icons는 무기 선택 화면에 쓰는 옆모습 아이콘(배경 투명, 총구가 오른쪽)을 만든다.
AI 메시는 각진 면이 뭉개지므로 총기는 단면 돌출 + 회전체 + 구멍 뚫기 + 베벨로 직접 만든다.
공구는 gunkit.py, 총마다의 모양은 guns/<이름>.py에 있다.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402

import gunkit  # noqa: E402
from guns import attachments, dmr, knife, lmg, pistol, revolver, rifle, shotgun, smg, sniper  # noqa: E402

BUILDERS = {
    "rifle_vk7": rifle.build,
    "smg_kestrel": smg.build,
    "shotgun_m90": shotgun.build,
    "sniper_lr12": sniper.build,
    "pistol_p9": pistol.build,
    "revolver_rv6": revolver.build,
    "knife_k7": knife.build,
    "dmr_dr8": dmr.build,
    "lmg_l75": lmg.build,
    # 조준경 몸통·소음기·보정기(game/weapons/attachment_parts.gd가 총에 붙인다). 아이콘은 없다.
    "attachments": attachments.build,
}


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    out_dir = args[0]
    png_dir = args[args.index("--preview") + 1] if "--preview" in args else ""
    icon_dir = args[args.index("--icons") + 1] if "--icons" in args else ""
    work = args[args.index("--work") + 1] if "--work" in args else os.path.join(out_dir, "work")
    only = [name for name in os.environ.get("ONLY", "").split(",") if name]
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(work, exist_ok=True)
    for name, builder in BUILDERS.items():
        if only and name not in only:
            continue
        if "--repaint" in args:
            # 칠할 거리(찍을 모양, 닳는 자리)는 지금의 코드로 새로 짓고, 구운 지도에 칠한다.
            bpy.ops.wm.read_factory_settings(use_empty=True)
            root = gunkit.repaint(name, work, json.loads(builder()["paint"]))
        else:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            root = builder()
            if os.environ.get("FAST"):
                # 모양만 빨리 볼 때: 굽지 않고 미리보기만.
                gunkit.preview(root, os.path.join(png_dir or out_dir, name + ".png"))
                continue
            gunkit.texture(root, name, work)
        gunkit.slim(root)
        tris = gunkit.triangles(root)
        bpy.ops.object.select_all(action="SELECT")
        path = os.path.join(out_dir, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                                  export_yup=True, export_apply=True,
                                  export_image_format="JPEG", export_image_quality=88)
        print(f"WEAPON {name} tris={tris} bytes={os.path.getsize(path)}", flush=True)
        if png_dir:
            os.makedirs(png_dir, exist_ok=True)
            gunkit.preview(root, os.path.join(png_dir, name + ".png"))
        if icon_dir and name != "attachments":
            os.makedirs(icon_dir, exist_ok=True)
            gunkit.icon(root, os.path.join(icon_dir, name + ".png"))


main()
