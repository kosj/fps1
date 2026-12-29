"""병사의 동작을 모은다: 옛 병사의 동작과 VARCO 3D의 Animate로 받은 GLB들을 한 뼈대로 옮긴다.

dress_soldier.py가 부른다(bpy, numpy). 원본은 저장소에 두지 않는다(README.md의 "병사 원본").

Animate의 결과는 동작마다 메시와 텍스처가 통째로 들어 있어(파일당 12MB) 동작만 가져온다.
1. 뼈마다 "쉬는 자세에서 돈 만큼"을 뼈대 좌표로 재어 옮기므로, 쉬는 자세가 조금 다른 뼈대에서 와도 맞는다.
2. 걷기와 달리기는 발의 주기를 찾아 되풀이가 이어지는 자리에서 두 걸음 몇 번만 잘라 내고, 끝을 처음에 섞어
   이음매를 없앤다. 첫 프레임은 왼발이 가장 앞에 있는 순간으로 맞춘다: 동작을 갈아타도 발이 이어진다
   (game/player/gait.gd).
3. 쓰러지는 동작은 맞는 순간부터 몸이 멎을 때까지만 남긴다.
이름이 -loop로 끝나는 동작은 Godot가 반복 재생으로 가져온다.
"""
import os

import bpy
import numpy as np
from mathutils import Matrix, Quaternion
from scipy import ndimage

FPS = 30
## 되풀이하는 동작: 이름 -> [파일, 남길 주기의 수, 몸을 돌려 바로잡는 각도(도)]. 파일이 None이면 옛 병사의 것이다.
LOOPS = {
    "walk_f": ("walk_f.glb", 2, 0.0), "walk_b": ("walk_b.glb", 2, 0.0),
    "walk_l": ("walk_l.glb", 2, 0.0), "walk_r": ("walk_r.glb", 2, 0.0),
    "run_f": (None, 2, 0.0), "run_b": (None, 2, 0.0), "run_l": (None, 2, 0.0), "run_r": (None, 2, 0.0),
    "low_f": ("low_f.glb", 2, 0.0), "low_b": ("low_b.glb", 2, 0.0),
    "low_l": ("low_l.glb", 2, 0.0), "low_r": ("low_r.glb", 2, 0.0),
    "sprint": ("sprint.glb", 2, -41.0),
}
## 가만히 있는 동작: 길이(초)만 자르고 끝을 처음에 섞는다.
STILL = {"idle": 4.5, "crouch_idle": 4.5}
## 쓰러지는 동작: 이름 -> [파일, 처음(초), 끝(초)].
FALLS = {
    "back": ("fall_back.glb", 4.55, 6.70), "front": ("fall_front.glb", 0.60, 2.45),
    "left": ("fall_left.glb", 4.45, 6.75), "right": ("fall_right.glb", 2.85, 5.10),
    "head": ("fall_head.glb", 0.90, 2.75), "run": ("fall_knees.glb", 2.85, 4.80),
    "low": ("fall_low.glb", 1.75, 3.75), "crumple": ("fall_crumple.glb", 0.25, 2.00),
}
MIX = 6
## 몸의 가장 낮은 곳을 맞추는 높이(모델 키 1 기준). 밑창은 땅에 살짝 눌린다.
SOLE = -0.002


def poses(armature, action, rate=FPS):
    """1/30초마다 [뼈마다 쉬는 자세에서 돈 회전(뼈대 좌표), 골반의 자리]. rate는 이 동작을 읽을 때의 장면 빠르기다."""
    scene = bpy.context.scene
    armature.animation_data_create()
    for track in list(armature.animation_data.nla_tracks):
        armature.animation_data.nla_tracks.remove(track)
    armature.animation_data.action = action
    if action.slots:
        armature.animation_data.action_slot = action.slots[0]
    armature.data.pose_position = "POSE"
    rest = {bone.name: bone.matrix_local.to_3x3().normalized() for bone in armature.data.bones}
    first, last = action.frame_range
    turns, places = [], []
    for time in np.arange(first, last + 0.001, rate / FPS):
        scene.frame_set(int(time), subframe=float(time - int(time)))
        turns.append([np.array((bone.matrix.to_3x3().normalized() @ rest[bone.name].transposed()).to_quaternion())
                      for bone in armature.pose.bones])
        places.append(np.array(armature.pose.bones["Hips"].matrix.translation)
                      - np.array(armature.data.bones["Hips"].head_local))
    return [bone.name for bone in armature.pose.bones], np.array(turns), np.array(places)


def turned(turns, places, degrees):
    """몸 전체를 위에서 보아 degrees만큼 돌린다(비스듬히 달리는 동작을 곧게 펴는 데 쓴다)."""
    spin = Quaternion((0.0, 0.0, 1.0), np.radians(degrees))
    made = np.array([[np.array(spin @ Quaternion(turn)) for turn in frame] for frame in turns])
    return made, places @ np.array(spin.to_matrix()).T


def same_side(turns):
    """이웃한 프레임의 사원수가 같은 반구에 있게 부호를 맞춘다."""
    turns = turns.copy()
    for frame in range(1, len(turns)):
        flip = (turns[frame] * turns[frame - 1]).sum(axis=-1) < 0.0
        turns[frame][flip] *= -1.0
    return turns


def feet(armature, names, turns, places):
    """프레임마다 두 발목의 자리(뼈대 좌표). 뼈의 회전을 따라 골반에서 내려간다."""
    bones = armature.data.bones
    made = []
    for side in ("Left", "Right"):
        spot = np.array([np.array(bones["Hips"].head_local)] * len(turns)) + places
        above = "Hips"
        for name in (side + "UpLeg", side + "Leg", side + "Foot"):
            step = np.array(bones[name].head_local) - np.array(bones[above].head_local)
            column = names.index(above)
            spot = spot + np.array([np.array(Quaternion(turn[column]).to_matrix() @ Matrix.Identity(3)) @ step
                                    for turn in turns])
            above = name
        made.append(spot)
    return made


class Skin:
    """몸의 점들을 동작에 따라 움직여 보고 가장 낮은 곳을 잰다(땅에 파묻히거나 떠 있는 동작을 바로잡는 데 쓴다)."""

    def __init__(self, armature, body):
        mesh = body.data
        part = np.empty(len(mesh.vertices), np.int32)
        mesh.attributes["part"].data.foreach_get("value", part)
        self.bones = [bone.name for bone in armature.data.bones]
        self.heads = np.array([bone.head_local[:] for bone in armature.data.bones])
        self.above = [self.bones.index(bone.parent.name) if bone.parent else -1 for bone in armature.data.bones]
        groups = [group.name for group in body.vertex_groups]
        some = np.nonzero(part == 0)[0][::2]
        self.points = np.array([mesh.vertices[int(index)].co[:] for index in some])
        self.share = np.zeros((len(some), len(self.bones)))
        for row, index in enumerate(some):
            for group in mesh.vertices[int(index)].groups:
                self.share[row, self.bones.index(groups[group.group])] = group.weight
        self.share /= np.maximum(self.share.sum(axis=1, keepdims=True), 1e-9)

    def lowest(self, names, turns, places):
        """프레임마다 몸의 가장 낮은 높이(모델 키 1 기준). 몇 점은 봐준다."""
        order = [names.index(bone) for bone in self.bones]
        low = np.empty(len(turns))
        for frame in range(len(turns)):
            spin = np.array([np.array(Quaternion(turns[frame][column]).to_matrix()) for column in order])
            joint = np.zeros_like(self.heads)
            for bone, above in enumerate(self.above):
                if above < 0:
                    joint[bone] = self.heads[bone]
                else:
                    joint[bone] = joint[above] + spin[above] @ (self.heads[bone] - self.heads[above])
            hips = self.bones.index("Hips")
            joint += self.heads[hips] + places[frame] - joint[hips]
            # 높이만 있으면 된다.
            offset = self.points[:, None, :] - self.heads[None, :, :]
            height = (offset * spin[None, :, 2, :]).sum(axis=2) + joint[None, :, 2]
            low[frame] = np.percentile((height * self.share).sum(axis=1), 0.6)
        return low


def loop_cut(armature, names, turns, places, cycles, way):
    """이음매 없는 주기 cycles개. way는 나아가는 쪽(뼈대 좌표의 가로 두 축)."""
    left, right = feet(armature, names, turns, places)
    apart = (left - right) @ way
    count = len(turns)
    wave = apart - apart.mean()
    match = np.array([(wave[:count - lag] * wave[lag:]).sum() / (count - lag) for lag in range(count * 3 // 4)])
    peaks = [lag for lag in range(9, len(match) - 1)
             if match[lag] > match[lag - 1] and match[lag] >= match[lag + 1] and match[lag] > 0.35 * match[0]]
    period = peaks[0]
    length = min(peaks, key=lambda lag: abs(lag - period * cycles))
    best = None
    for start in range(1, count - length - MIX):
        # 왼발이 가장 앞에 있는 프레임 가운데 끝과 처음의 자세가 가장 비슷한 곳.
        if apart[start] < max(apart[start - 1], apart[start + 1]):
            continue
        same = np.abs((turns[start:start + 3] * turns[start + length:start + length + 3]).sum(axis=-1))
        gap = (1.0 - same).sum() + np.abs(places[start] - places[start + length]).sum() * 2.0
        if best is None or gap < best[0]:
            best = (gap, start)
    start = best[1]
    return blend_ends(turns, places, start, length) + (length / round(length / period),)


def blend_ends(turns, places, start, length):
    """[start, start+length)를 남기고, 뒤에 이어지는 프레임을 처음에 섞어 되풀이가 이어지게 한다."""
    cut, moved = turns[start:start + length + 1].copy(), places[start:start + length + 1].copy()
    spare = min(MIX, len(turns) - start - length - 1)
    for frame in range(spare):
        share = 1.0 - (frame + 0.0) / spare
        later = turns[start + length + frame]
        later = np.where(((later * cut[frame]).sum(axis=-1) < 0.0)[:, None], -later, later)
        mixed = cut[frame] * (1.0 - share) + later * share
        cut[frame] = mixed / np.linalg.norm(mixed, axis=-1, keepdims=True)
        moved[frame] = moved[frame] * (1.0 - share) + places[start + length + frame] * share
    cut[-1], moved[-1] = cut[0], moved[0]
    return cut, moved


def write(armature, name, names, turns, places):
    """뼈대 좌표의 회전을 뼈의 회전으로 바꿔 동작 하나로 적고, 내보낼 NLA 트랙에 올린다."""
    turns = same_side(turns)
    bones = armature.data.bones
    rest = {bone.name: bone.matrix_local.to_3x3().normalized() for bone in bones}
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    armature.animation_data_create()
    armature.animation_data.action = action
    keys = {bone: [] for bone in names}
    for frame in range(len(turns)):
        whole = {bone: Quaternion(turns[frame][column]).to_matrix() @ rest[bone]
                 for column, bone in enumerate(names)}
        for bone in names:
            above = bones[bone].parent
            if above is None:
                local = rest[bone].transposed() @ whole[bone]
            else:
                stand = rest[above.name].transposed() @ rest[bone]
                local = stand.transposed() @ whole[above.name].transposed() @ whole[bone]
            keys[bone].append(np.array(local.to_quaternion()))
    mover = bones["Hips"].parent or bones["Hips"]
    basis = np.array(rest[mover.name].transposed())
    for bone in armature.pose.bones:
        bone.rotation_mode = "QUATERNION"
    for bone in names:
        values = same_side(np.array(keys[bone])[:, None, :])[:, 0]
        for channel in range(4):
            curve(armature, action, 'pose.bones["%s"].rotation_quaternion' % bone, channel, values[:, channel])
    # 옮기는 것은 골반의 부모 뼈(Root)다. Root가 돌지 않을 때의 자리만 쓴다.
    for channel, values in enumerate((places @ basis.T).T):
        curve(armature, action, 'pose.bones["%s"].location' % mover.name, channel, values)
    armature.animation_data.action = None
    track = armature.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 0, action)
    strip.name = name
    if action.slots:
        strip.action_slot = action.slots[0]


def curve(armature, action, path, channel, values):
    made = action.fcurve_ensure_for_datablock(armature, path, index=channel)
    made.keyframe_points.add(len(values))
    flat = np.empty(len(values) * 2)
    flat[0::2], flat[1::2] = np.arange(len(values)), values
    made.keyframe_points.foreach_set("co", flat)
    made.update()


def add_clips(armature, body, folder):
    """armature(옛 병사의 뼈대)의 동작을 모두 새로 만든 것으로 바꾼다. 동작마다 나아가는 빠르기를 찍는다.
    body는 이 뼈대를 입은 몸이다: 디딘 발과 누운 몸이 땅(높이 0)에 닿게 높이를 맞춘다."""
    skin = Skin(armature, body)
    old = {action.name.replace("-loop", ""): action for action in bpy.data.actions}
    # 옛 동작은 뼈대를 읽을 때의 빠르기로 적혀 있다. 새로 읽는 것부터 FPS다.
    rate = bpy.context.scene.render.fps
    bpy.context.scene.render.fps = FPS
    made = {}

    def source(path, name):
        if path is None:
            return poses(armature, old[name], rate)
        before = set(bpy.data.objects)
        actions = set(bpy.data.actions)
        bpy.ops.import_scene.gltf(filepath=os.path.join(folder, path))
        fresh = [obj for obj in bpy.data.objects if obj not in before]
        rig = next(obj for obj in fresh if obj.type == "ARMATURE")
        result = poses(rig, next(action for action in bpy.data.actions if action not in actions))
        for obj in fresh:
            bpy.data.objects.remove(obj, do_unlink=True)
        return result

    for name, seconds in STILL.items():
        names, turns, places = source(None, name)
        turns = same_side(turns)
        cut, moved = blend_ends(turns, places, 0, min(int(seconds * FPS), len(turns) - MIX - 2))
        moved[:, 2] -= np.median(skin.lowest(names, cut[::10], moved[::10])) - SOLE
        made[name + "-loop"] = (names, cut, moved)
    ways = {"f": (0.0, -1.0, 0.0), "b": (0.0, 1.0, 0.0), "l": (1.0, 0.0, 0.0), "r": (-1.0, 0.0, 0.0)}
    for name, (path, cycles, turn) in LOOPS.items():
        names, turns, places = source(path, name)
        turns, places = turned(turns, places, turn) if turn else (turns, places)
        turns = same_side(turns)
        way = np.array(ways.get(name[-1] if "_" in name else "f"))
        cut, moved, period = loop_cut(armature, names, turns, places, cycles, way)
        moved[:, 2] -= np.percentile(skin.lowest(names, cut, moved), 25) - SOLE
        made[name + "-loop"] = (names, cut, moved)
        left, right = feet(armature, names, cut, moved)
        speed = []
        for foot in (left, right):
            low = foot[:-1, 2] < np.percentile(foot[:, 2], 40)
            speed.append((-np.diff(foot, axis=0) * FPS)[low])
        print("CLIP %-10s %3d frames, period %.2f s, speed %s m/s" % (
            name, len(cut), period / FPS, (np.median(np.concatenate(speed), axis=0) * 1.8).round(2)))
    for name, (path, start, end) in FALLS.items():
        names, turns, places = source(path, name)
        first, last = int(start * FPS), min(int(end * FPS), len(turns) - 1)
        # 프레임마다 가장 낮은 곳이 땅 위에 오게 든다. 튀는 값이 떨림이 되지 않게 고르게 한다.
        low = skin.lowest(names, turns[first:last + 1], places[first:last + 1])
        lift = ndimage.gaussian_filter1d(ndimage.maximum_filter1d(SOLE - low, 5, mode="nearest"), 2.0, mode="nearest")
        places[first:last + 1, 2] += lift
        made["fall_" + name] = (names, same_side(turns)[first:last + 1], places[first:last + 1])
        print("LIFT %.3f to %.3f m" % (lift.min() * 1.8, lift.max() * 1.8))
        print("CLIP fall_%-6s %3d frames, hips move %s m" % (
            name, last - first, ((places[last] - places[first]) * 1.8).round(2)))
    for track in list(armature.animation_data.nla_tracks):
        armature.animation_data.nla_tracks.remove(track)
    armature.animation_data.action = None
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    for name, (names, turns, places) in made.items():
        write(armature, name, names, turns, places)
