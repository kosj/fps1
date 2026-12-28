"""웹 빌드를 GitHub Pages에 올릴 모양으로 배치한다.

휴대폰이 받는 양을 줄이려고 나눈다.

    site/index.html                  최신 빌드로 넘겨 주는 페이지
    site/v/<빌드>/index.html, .pck   빌드마다 바뀌는 작은 본 팩(코드와 장면)
    site/engine/<해시>/index.wasm    엔진(Godot 버전이 같으면 그대로)
    site/assets/<해시>.pck           에셋 팩(tools/web/make_asset_pack.gd): 시작할 때 받는 heavy와 light,
                                     맵을 고를 때 받는 map_*

엔진과 에셋 팩은 내용 해시로 이름을 붙여, 바뀌지 않았으면 주소도 같아 브라우저 캐시를 그대로 쓴다.
--reuse에 이전 사이트 폴더를 주면 같은 이름의 파일을 그쪽에서 가져온다(가져오기 결과가 매번
바이트 단위로 같지 않아도 캐시가 깨지지 않게).
크기 예산(BUDGET_MB)을 넘으면 실패한다. 예산을 올리기 전에 무엇이 커졌는지 먼저 본다.

    python3 tools/web/stage_site.py --export build/web --packs build/packs --version <커밋> \\
        --out build/site [--reuse old]
"""

import argparse
import gzip
import hashlib
import json
import re
import shutil
from pathlib import Path

ENGINE_FILES = ["index.js", "index.wasm", "index.audio.worklet.js", "index.audio.position.worklet.js"]
VERSION_FILES = ["index.pck", "index.png", "index.icon.png", "index.apple-touch-icon.png"]
BOOT_PACKS = ["heavy", "light"]
# 받는 동안 보이는 그림(tools/web/shell.html의 배경).
BACKDROP = Path("game/ui/maps/backdrop.jpg")
# 첫 화면까지 받는 양(압축해서 보내는 크기)과 맵 하나의 양.
BUDGET_MB = {"boot": 32.0, "map": 14.0}
# 페이지는 시작 팩을 <이름>.pck로 미리 받아 두고, 엔진이 시작하기 전까지 기다린다. 맵 팩은 게임이
# window.fps1.fetch로 부탁할 때 받는다(game/core/asset_pack.gd).
PRELOAD = """
const PACK_URLS = %(urls)s;
const PACK_SIZES = %(sizes)s;
window.fps1 = {
  maps: %(maps)s,
  state: {},
  got: {},
  fetch(name) {
    if (this.state[name] === 'loading' || this.state[name] === 'ready') return;
    this.state[name] = 'loading';
    this.got[name] = 0;
    (async () => {
      const response = await fetch(PACK_URLS[name]);
      if (!response.ok) throw new Error('HTTP ' + response.status);
      const bytes = new Uint8Array(PACK_SIZES[name]);
      const reader = response.body.getReader();
      for (;;) {
        const part = await reader.read();
        if (part.done) break;
        bytes.set(part.value, this.got[name]);
        this.got[name] += part.value.length;
      }
      if (this.got[name] !== bytes.length) throw new Error('incomplete download');
      engine.copyToFS(name + '.pck', bytes);
      this.state[name] = 'ready';
    })().catch((error) => {
      console.warn('pack ' + name + ': ' + error);
      this.state[name] = 'failed';
    });
  },
  progress(names) {
    let got = 0;
    let all = 0;
    for (const name of names) {
      all += PACK_SIZES[name];
      got += this.state[name] === 'ready' ? PACK_SIZES[name] : (this.got[name] || 0);
    }
    return all > 0 ? got / all : 1;
  },
};
const assetsReady = Promise.all(%(boot)s.map(
  (name) => engine.preloadFile(PACK_URLS[name], name + '.pck')));
const startEngine = engine.start.bind(engine);
engine.start = (override) => assetsReady.then(() => startEngine(override));
"""
REDIRECT = """<!doctype html>
<meta charset="utf-8">
<meta http-equiv="cache-control" content="no-cache">
<title>IRONYARD</title>
<script>location.replace("v/%s/index.html" + location.search)</script>
"""


def sha(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def place(source: Path, target: Path, reuse: Path | None, relative: str) -> None:
    """target에 파일을 둔다. 이전 사이트에 같은 이름이 있으면 그 바이트를 그대로 쓴다."""
    target.parent.mkdir(parents=True, exist_ok=True)
    previous = reuse / relative if reuse else None
    shutil.copyfile(previous if previous and previous.is_file() else source, target)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--export", required=True, type=Path, help="Web 프리셋으로 내보낸 폴더")
    parser.add_argument("--packs", required=True, type=Path, help="make_asset_pack.gd가 만든 폴더")
    parser.add_argument("--version", required=True)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--reuse", type=Path)
    args = parser.parse_args()

    out: Path = args.out
    if out.exists():
        shutil.rmtree(out)
    engine_id = sha(args.export / "index.wasm")[:16]
    engine_rel = f"engine/{engine_id}"
    listed = json.loads((args.packs / "packs.json").read_text(encoding="utf-8"))
    packs = {name: f"assets/{pack['hash'][:16]}.pck" for name, pack in listed["packs"].items()}
    version_dir = out / "v" / args.version

    for name in ENGINE_FILES:
        place(args.export / name, out / engine_rel / name, args.reuse, f"{engine_rel}/{name}")
    for name, relative in packs.items():
        place(args.packs / f"{name}.pck", out / relative, args.reuse, relative)
    sizes = {name: (out / relative).stat().st_size for name, relative in packs.items()}
    for name in VERSION_FILES:
        version_dir.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(args.export / name, version_dir / name)

    html = (args.export / "index.html").read_text(encoding="utf-8")
    match = re.search(r"const GODOT_CONFIG = (\{.*?\});", html)
    if not match:
        raise SystemExit("GODOT_CONFIG not found in index.html")
    config = json.loads(match.group(1))
    up = "../../"
    config["executable"] = f"{up}{engine_rel}/index"
    config["mainPack"] = "index.pck"
    config["fileSizes"] = {
        "index.pck": (version_dir / "index.pck").stat().st_size,
        f"{up}{engine_rel}/index.wasm": (out / engine_rel / "index.wasm").stat().st_size,
        **{f"{up}{packs[name]}": sizes[name] for name in BOOT_PACKS},
    }
    html = html.replace(match.group(0), "const GODOT_CONFIG = %s;" % json.dumps(config))
    html = html.replace('<script src="index.js"></script>', f'<script src="{up}{engine_rel}/index.js"></script>')
    anchor = "const engine = new Engine(GODOT_CONFIG);"
    if anchor not in html or f"{up}{engine_rel}/index.js" not in html:
        raise SystemExit("unexpected index.html layout")
    preload = PRELOAD % {
        "urls": json.dumps({name: up + relative for name, relative in packs.items()}),
        "sizes": json.dumps(sizes),
        "maps": json.dumps(listed["maps"]),
        "boot": json.dumps(BOOT_PACKS),
    }
    html = html.replace(anchor, anchor + preload)
    boot_mb = sent(out / engine_rel / "index.wasm") + sent(version_dir / "index.pck") \
        + sum(sent(out / packs[name]) for name in BOOT_PACKS)
    html = html.replace("const BOOT_MB = 0;", "const BOOT_MB = %d;" % round(boot_mb))
    backdrop = f"assets/{sha(BACKDROP)[:16]}.jpg"
    shutil.copyfile(BACKDROP, out / backdrop)
    html = html.replace("backdrop.jpg", up + backdrop)
    (version_dir / "index.html").write_text(html, encoding="utf-8")

    (out / "index.html").write_text(REDIRECT % args.version, encoding="utf-8")
    (out / ".nojekyll").touch()
    report(out, engine_rel, version_dir, packs, listed["maps"])


def sent(path: Path) -> float:
    """GitHub Pages가 gzip으로 보내는 크기(MB)."""
    return len(gzip.compress(path.read_bytes(), 6)) / 1e6


def report(out: Path, engine_rel: str, version_dir: Path, packs: dict, maps: dict) -> None:
    """받는 양을 표로 찍고 예산을 넘으면 실패한다."""
    boot = {
        "engine": sent(out / engine_rel / "index.wasm") + sent(out / engine_rel / "index.js"),
        "code and scenes": sent(version_dir / "index.pck"),
        **{name: sent(out / packs[name]) for name in BOOT_PACKS},
    }
    pack_mb = {name: sent(out / relative) for name, relative in packs.items()}
    per_map = {name: sum(pack_mb[pack] for pack in used) for name, used in maps.items()}
    print("SIZE boot %.1f MB: %s" % (
        sum(boot.values()), ", ".join("%s %.1f" % item for item in boot.items())))
    print("SIZE maps: %s" % ", ".join("%s %.1f MB" % item for item in per_map.items()))
    problems = []
    if sum(boot.values()) > BUDGET_MB["boot"]:
        problems.append("boot download is over %.0f MB" % BUDGET_MB["boot"])
    problems += [f"{name} is over {BUDGET_MB['map']:.0f} MB"
                 for name, size in per_map.items() if size > BUDGET_MB["map"]]
    if problems:
        raise SystemExit("size budget: " + "; ".join(problems))


if __name__ == "__main__":
    main()
