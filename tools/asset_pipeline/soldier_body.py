"""병사의 몸: 200만 면짜리 고해상도 조각에서 게임에 쓸 겉껍질을 만들고, 조각의 요철과 색을 새 UV로 굽는다.

dress_soldier.py가 부른다(numpy, scipy, scikit-image, numba, embreex, fast-simplification).

원본(저장소에 두지 않는다): VARCO 3D에서 회색 병사 그림 하나로 만든 메시(200만 면)와, 같은 메시에 아군·적의
차림을 입힌 텍스처 두 벌. 번호는 README.md의 "병사 원본"에 적어 두었다.
1. shell()   조각을 복셀로 채워 속이 빈 겹을 없애고, 겉면만 다시 떠서 면을 줄인다. 손과 마이크는 이때 지운다.
2. fit()     다리를 벌린 정도와 팔의 자리를 옛 병사의 뼈대에 맞춘다. 뼈대와 판정 원기둥은 그대로다.
3. Baker     UV의 점마다 조각으로 광선을 쏘아 접선 공간 노멀, 가림, 두 벌의 색과 거칠기를 옮긴다.
좌표는 옛 모델과 같다(키 1.0, +X 왼쪽, -Y 앞, +Z 위). 몸의 가운데는 x = MIDDLE이다.
"""
import numba
import numpy as np
from scipy import ndimage, sparse
from scipy.spatial import cKDTree

MIDDLE = 0.0275
## 원본 조각을 옛 모델의 자리로 옮기는 값.
OFFSET = np.array([MIDDLE, 0.16, 0.4985])
VOXEL = 0.0021
## 소매를 자르는 자리(가운데에서). 그 밖의 손은 1인칭과 같은 장갑으로 바꾼다.
SLEEVE_END = 0.372
## 옛 병사와 새 조각의 가운데 줄을 재어 맞춘 표: 다리 [높이, 안쪽으로, 뒤로], 팔 [가운데에서, 뒤로, 위로].
LEGS = np.array([[0.02, 0.0215, 0.012], [0.10, 0.0225, 0.009], [0.18, 0.0190, 0.006], [0.26, 0.0130, 0.007],
                 [0.34, 0.0065, 0.002], [0.42, 0.0045, -0.004], [0.50, 0.0, -0.002], [0.56, 0.0, 0.0]])
ARMS = np.array([[0.09, 0.0, 0.0], [0.14, 0.013, 0.013], [0.22, 0.018, 0.020], [0.30, 0.025, 0.024],
                 [0.38, 0.027, 0.022]])


def parts_of(faces, count):
    links = sparse.coo_matrix((np.ones(len(faces) * 2), (np.r_[faces[:, 0], faces[:, 1]],
                                                         np.r_[faces[:, 1], faces[:, 2]])), shape=(count,) * 2)
    return sparse.csgraph.connected_components(links, directed=False)[1]


def biggest(points, faces):
    """가장 큰 덩어리만 남긴다(떠 있는 부스러기를 버린다)."""
    label = parts_of(faces, len(points))[faces[:, 0]]
    faces = faces[label == np.argmax(np.bincount(label))]
    used, faces = np.unique(faces, return_inverse=True)
    return points[used], faces.reshape(-1, 3)


def weld(points, faces):
    """UV 솔기에서 갈라진 점을 붙인다."""
    _keys, back = np.unique(np.round(points * 1e5).astype(np.int64), axis=0, return_inverse=True)
    back = back.ravel()
    count = np.bincount(back)
    points = np.stack([np.bincount(back, points[:, axis]) / count for axis in range(3)], axis=1)
    faces = back[faces]
    whole = (faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])
    return biggest(points, faces[whole])


def shell(points, faces, target, voxel=VOXEL, trim=None):
    """겉껍질: 복셀로 채워 겉면만 다시 뜨고, 점을 원본의 겉면에 붙인 뒤 target개까지 면을 줄인다.
    trim(x, y, z)이 참인 칸은 지운다."""
    import fast_simplification
    from skimage import measure
    low = points.min(axis=0) - 6 * voxel
    size = np.ceil((points.max(axis=0) + 6 * voxel - low) / voxel).astype(int)
    grid = np.zeros(size, bool)
    corners = points[faces]
    for weight in ((1, 0, 0), (0, 1, 0), (0, 0, 1), (1 / 3, 1 / 3, 1 / 3), (.5, .5, 0), (0, .5, .5), (.5, 0, .5)):
        cell = ((np.tensordot(corners, weight, axes=(1, 0)) - low) / voxel).astype(int)
        grid[cell[:, 0], cell[:, 1], cell[:, 2]] = True
    skin = ndimage.binary_closing(grid, iterations=2)
    solid = skin.copy()
    for level in range(size[2]):
        solid[:, :, level] |= ndimage.binary_fill_holes(skin[:, :, level])
    for level in range(size[0]):
        solid[level] |= ndimage.binary_fill_holes(skin[level])
    if trim is not None:
        axes = [low[axis] + (np.arange(size[axis]) + 0.5) * voxel for axis in range(3)]
        solid &= ~trim(axes[0][:, None, None], axes[1][None, :, None], axes[2][None, None, :])
    field = ndimage.gaussian_filter(solid.astype(np.float32), 0.8)
    made, sides, _normals, _values = measure.marching_cubes(field, 0.5)
    made = (made + 0.5) * voxel + low
    made, sides = biggest(made, sides[:, ::-1])
    away, near = cKDTree(points).query(made, distance_upper_bound=2.2 * voxel, workers=2)
    found = np.isfinite(away)
    made[found] += (points[near[found]] - made[found]) * 0.85
    made, sides = made.astype(np.float32), sides.astype(np.int32)
    for goal in (120000, 50000, 24000, target):
        if goal < len(sides):
            made, sides = fast_simplification.simplify(made, sides, target_count=max(goal, target), agg=5)
    return made.astype(np.float64), sides


def body_trim(x, y, z):
    """손과, 입 앞으로 튀어나온 마이크와 그 줄기."""
    tip = (x > 0.0435) & (y < 0.0905) & (z > 0.826) & (z < 0.866)
    stalk = (x > 0.0620) & (y < 0.1290) & (z > 0.851) & (z < 0.884)
    return (np.abs(x - MIDDLE) > SLEEVE_END) | tip | stalk


def smooth(low, high, value):
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def fit(points):
    """새 조각의 팔다리를 옛 병사의 자리로 옮긴다. 소매 끝은 장갑의 손목에 맞게 조금 오므린다."""
    points = points.copy()
    x, z = points[:, 0] - MIDDLE, points[:, 2]
    side, wide = np.sign(x), np.abs(x)
    leg = smooth(0.0, 0.05, wide) * (z < 0.60)
    points[:, 0] -= side * leg * np.interp(z, LEGS[:, 0], LEGS[:, 1])
    points[:, 1] += (z < 0.60) * np.interp(z, LEGS[:, 0], LEGS[:, 2])
    arm = z > 0.70
    cuff = smooth(0.338, SLEEVE_END, wide) * arm
    for sign in (-1.0, 1.0):
        end = arm & (side == sign) & (wide > 0.33)
        middle = points[end][:, 1:].mean(axis=0)
        points[end, 1:] = middle + (points[end, 1:] - middle) * (1.0 - 0.20 * cuff[end])[:, None]
    points[:, 1] += arm * np.interp(wide, ARMS[:, 0], ARMS[:, 1])
    points[:, 2] += arm * np.interp(wide, ARMS[:, 0], ARMS[:, 2])
    return points


def borrow_weights(points, old_points, old_weights):
    """옛 병사의 뼈 몫을 가까운 점들에서 빌려 온다. old_weights는 [점, 뼈] 표."""
    away, near = cKDTree(old_points).query(points, k=8, workers=2)
    share = 1.0 / np.maximum(away, 1e-4) ** 2
    made = (old_weights[near] * share[:, :, None]).sum(axis=1)
    return made / np.maximum(made.sum(axis=1, keepdims=True), 1e-9)


# ---------------------------------------------------------------- 굽기


@numba.njit(cache=True)
def fill_uv(uv, size):
    """UV 그림의 칸마다 [면 번호, 무게 셋]. 빈 칸은 -1."""
    face = np.full((size, size), -1, np.int32)
    share = np.zeros((size, size, 3), np.float32)
    for index in range(len(uv)):
        a, b, c = uv[index, 0] * size, uv[index, 1] * size, uv[index, 2] * size
        area = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(area) < 1e-9:
            continue
        for row in range(max(int(min(a[1], b[1], c[1]) - 1), 0), min(int(max(a[1], b[1], c[1]) + 2), size)):
            for col in range(max(int(min(a[0], b[0], c[0]) - 1), 0), min(int(max(a[0], b[0], c[0]) + 2), size)):
                x, y = col + 0.5, row + 0.5
                second = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / area
                third = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / area
                first = 1.0 - second - third
                if first >= -0.02 and second >= -0.02 and third >= -0.02:
                    face[row, col] = index
                    share[row, col, 0], share[row, col, 1], share[row, col, 2] = first, second, third
    return face, share


def spread(share, corner_values):
    """세 귀퉁이의 값을 무게대로 섞는다."""
    return (corner_values * share[:, :, None]).sum(axis=1)


def unit(vectors):
    return vectors / np.maximum(np.linalg.norm(vectors, axis=-1, keepdims=True), 1e-12)


class High:
    """고해상도 조각 하나: 광선을 받고, 맞은 자리의 노멀과 그림의 값을 돌려준다."""

    def __init__(self, points, faces, uv=None, pictures=None):
        from embreex import rtcore_scene
        from embreex.mesh_construction import TriangleMesh
        self.points, self.faces, self.uv = points.astype(np.float32), faces, uv
        self.pictures = pictures or {}
        self.scene = rtcore_scene.EmbreeScene()
        TriangleMesh(self.scene, self.points[faces])
        corners = self.points[faces].astype(np.float64)
        flat = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
        normal = np.zeros((len(points), 3))
        for corner in range(3):
            for axis in range(3):
                normal[:, axis] += np.bincount(faces[:, corner], flat[:, axis], len(points))
        self.normals = unit(normal).astype(np.float32)

    def cast(self, start, way):
        """[맞은 면(-1이면 빗나감), 거리]."""
        hit = self.scene.run(start.astype(np.float32), way.astype(np.float32), output=1)
        return hit["primID"], hit["tfar"]

    def closest(self, place, normal, reach):
        """겉면의 점에서 노멀을 따라 안팎으로 가장 가까운 조각의 [면, 무게 셋, 맞은 자리]."""
        start = place + normal * reach
        face, away = self.cast(start, -normal)
        missed = (face < 0) | (away > reach * 2.2)
        spot = start - normal * away[:, None]
        if missed.any():
            _far, near = self._tree().query(place[missed], workers=2)
            face[missed] = self.first_face[near]
            spot[missed] = self.points[near]
        corner = self.points[self.faces[face]].astype(np.float64)
        one, two, to = corner[:, 1] - corner[:, 0], corner[:, 2] - corner[:, 0], spot - corner[:, 0]
        aa, ab, bb = (one * one).sum(1), (one * two).sum(1), (two * two).sum(1)
        pa, pb = (to * one).sum(1), (to * two).sum(1)
        down = np.maximum(aa * bb - ab * ab, 1e-20)
        second, third = (bb * pa - ab * pb) / down, (aa * pb - ab * pa) / down
        share = np.clip(np.stack([1.0 - second - third, second, third], axis=1), 0.0, 1.0)
        return face, share / share.sum(axis=1, keepdims=True), spot, missed

    def _tree(self):
        if not hasattr(self, "tree"):
            self.tree = cKDTree(self.points)
            self.first_face = np.zeros(len(self.points), np.int64)
            for corner in range(3):
                self.first_face[self.faces[:, corner]] = np.arange(len(self.faces))
        return self.tree

    def normal_at(self, face, share):
        return unit(spread(share, self.normals[self.faces[face]].astype(np.float64)))

    def color_at(self, name, face, share, blur=1.0):
        picture = self.pictures[name]
        at = spread(share, self.uv[face].astype(np.float64))
        high, wide = picture.shape[:2]
        where = [(1.0 - at[:, 1]) * high - 0.5, at[:, 0] * wide - 0.5]
        return np.stack([ndimage.map_coordinates(picture[:, :, channel].astype(np.float32), where, order=1,
                                                 mode="nearest") for channel in range(3)], axis=1) / 255.0

    def openness(self, place, normal, rays=40, length=0.09, seed=1):
        """둘레가 트인 정도(0~1): 반구로 흩뿌린 광선이 가까이서 막히지 않는 몫."""
        rng = np.random.default_rng(seed)
        helper = np.where(np.abs(normal[:, 2:3]) < 0.9, [[0.0, 0.0, 1.0]], [[1.0, 0.0, 0.0]])
        side = unit(np.cross(helper, normal))
        up = np.cross(normal, side)
        turn = rng.random(len(place)) * 2.0 * np.pi
        total = np.zeros(len(place))
        golden = np.pi * (3.0 - np.sqrt(5.0))
        for index in range(rays):
            radius = np.sqrt((index + 0.5) / rays)
            angle = turn + index * golden
            way = side * (radius * np.cos(angle))[:, None] + up * (radius * np.sin(angle))[:, None] \
                + normal * np.sqrt(1.0 - radius * radius)
            face, away = self.cast(place + normal * 0.0009, way)
            total += np.where(face < 0, 1.0, np.clip(away / length, 0.0, 1.0) ** 0.7)
        return total / rays


# ---------------------------------------------------------------- 앞모습 그림


FRONT = 1024
## 앞모습 그림에 메시를 겹치는 값: 가운데 x, 위 z 1.0-0.5가 놓이는 y, 1.0의 화소 수, 원근.
FRONT_START = np.array([510.75, 498.0, 976.3, 0.0095])


@numba.njit(cache=True)
def draw_front(points, faces, size):
    """앞에서 본 [면 번호, 무게 셋, 깊이]."""
    depth = np.full((size, size), 1e9, np.float32)
    face = np.full((size, size), -1, np.int32)
    share = np.zeros((size, size, 3), np.float32)
    for index in range(len(faces)):
        a, b, c = points[faces[index, 0]], points[faces[index, 1]], points[faces[index, 2]]
        area = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(area) < 1e-12:
            continue
        for row in range(max(int(min(a[1], b[1], c[1])), 0), min(int(max(a[1], b[1], c[1])) + 2, size)):
            for col in range(max(int(min(a[0], b[0], c[0])), 0), min(int(max(a[0], b[0], c[0])) + 2, size)):
                x, y = col + 0.5, row + 0.5
                second = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / area
                third = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / area
                first = 1.0 - second - third
                if first < -1e-5 or second < -1e-5 or third < -1e-5:
                    continue
                away = first * a[2] + second * b[2] + third * c[2]
                if away < depth[row, col]:
                    depth[row, col] = away
                    face[row, col] = index
                    share[row, col, 0], share[row, col, 1], share[row, col, 2] = first, second, third
    return face, share, depth


class Front:
    """앞모습 그림을 조각의 앞면에 맞춘다. 윤곽으로 자리와 크기를 잡고, 남은 몇 화소의 어긋남은 옅은 텍스처를
    입힌 조각의 앞모습과 그림 사이의 광류로 편다."""

    def __init__(self, high, name, picture):
        from scipy import optimize
        from skimage.registration import optical_flow_tvl1
        self.picture = picture.astype(np.float32) / 255.0
        ink = picture.min(axis=2) < 235
        some = high.points[::7].astype(np.float64)

        def off(place):
            at = self.screen(some, place).astype(int).clip(0, FRONT - 1)
            mask = np.zeros((FRONT, FRONT), bool)
            mask[at[:, 1], at[:, 0]] = True
            mask = ndimage.binary_closing(mask, iterations=2)
            return (mask[:, 160:864] ^ ink[:, 160:864]).sum()

        start = [FRONT_START + step for step in np.array(
            [[0, 0, 0, 0], [4, 0, 0, 0], [0, 4, 0, 0], [0, 0, 9, 0], [0, 0, 0, 0.1]])]
        self.place = optimize.minimize(off, FRONT_START, method="Nelder-Mead",
                                       options={"initial_simplex": start, "maxiter": 90}).x
        flat = np.concatenate([self.screen(high.points, self.place), high.points[:, 1:2]], axis=1)
        face, share, depth = draw_front(flat.astype(np.float64), high.faces, FRONT)
        seen = face >= 0
        drawn = np.ones((FRONT, FRONT, 3), np.float32)
        drawn[seen] = high.color_at(name, face[seen], share[seen])
        self.depth = np.where(seen, depth, 9.0)
        tone = [ndimage.gaussian_filter(image.mean(axis=2), 0.7) for image in (drawn, self.picture)]
        self.flow = optical_flow_tvl1(tone[0], tone[1], attachment=8, tightness=0.5, num_warp=6)

    @staticmethod
    def screen(points, place):
        near = place[2] / (1.0 + place[3] * (points[:, 1] - 0.16))
        return np.stack([place[0] + (points[:, 0] - MIDDLE) * near, place[1] - (points[:, 2] - 0.5) * near], axis=1)

    def color(self, points, normals):
        """[색, 앞에서 바로 보이는 정도(0~1)]."""
        at = self.screen(points, self.place)
        grid = [at[:, 1] - 0.5, at[:, 0] - 0.5]
        shift = [ndimage.map_coordinates(part, grid, order=1, mode="nearest") for part in self.flow]
        where = [grid[0] + shift[0], grid[1] + shift[1]]
        color = np.stack([ndimage.map_coordinates(self.picture[:, :, channel], where, order=1, mode="nearest")
                          for channel in range(3)], axis=1)
        deep = ndimage.map_coordinates(ndimage.minimum_filter(self.depth, 3), grid, order=0, mode="nearest")
        seen = (points[:, 1] < deep + 0.006) & (color.min(axis=1) < 0.90)
        return color, seen * smooth(0.28, 0.62, -normals[:, 1])
