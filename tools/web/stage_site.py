"""웹 빌드를 GitHub Pages에 올릴 모양으로 배치한다.

휴대폰이 받는 양을 줄이려고 나눈다.

    site/index.html                  최신 빌드의 페이지. 늘 이 주소에서 열리므로 주소창과 초대 링크에 빌드
                                     이름이 들어가지 않고, 새로 고침하면 새 빌드가 열린다
    site/404.html                    없는 주소(지난 빌드로 가는 옛 링크)를 첫 페이지로 보낸다
    site/v/<빌드>/index.pck          빌드마다 바뀌는 작은 본 팩(코드와 장면)과 아이콘
    site/engine/<해시>/index.wasm    엔진(Godot 버전이 같으면 그대로)
    site/assets/<해시>.pck           에셋 팩(tools/web/make_asset_pack.gd): 시작할 때 받는 light, 맵을 고를 때
                                     받는 heavy(병사와 총)와 map_*, 뒤에서 받는 나머지(later)
    site/versions.json               남아 있는 빌드와 저마다 쓰는 파일(새것부터)

엔진과 에셋 팩은 내용 해시로 이름을 붙여, 바뀌지 않았으면 주소도 같아 브라우저 캐시를 그대로 쓴다.
--reuse에 이전 사이트 폴더를 주면
- 같은 이름의 파일을 그쪽에서 가져온다(가져오기 결과가 매번 바이트 단위로 같지 않아도 캐시가 깨지지 않게).
- 지난 빌드 KEEP - 1개의 파일을 남긴다. 배포할 때 이미 열려 있던 탭이 맵과 총을 마저 받을 수 있고, 첫 페이지가
  브라우저와 CDN에 10분쯤 남아 있어도(GitHub Pages) 그 페이지가 가리키는 파일이 있다.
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
BOOT_PACKS = ["light"]
# 어느 맵에나 필요한 팩. 맵마다의 목록에 들어 있다(tools/web/make_asset_pack.gd).
MATCH_PACKS = ["heavy"]
# 남겨 두는 빌드의 수(이번 것까지).
KEEP = 3
# 받는 동안 보이는 그림(tools/web/shell.html의 배경).
BACKDROP = Path("game/ui/maps/backdrop.jpg")
# 압축해서 보내는 크기의 한도: 첫 화면까지, 맵 하나, 첫 화면부터 첫 경기까지(시작 + 병사와 총 + 가장 큰 맵),
# 뒤에서 받는 것.
BUDGET_MB = {"boot": 14.5, "map": 14.0, "first match": 36.0, "later": 14.0}
# 페이지는 시작 팩을 <이름>.pck로 미리 받아 두고, 엔진이 시작하기 전까지 기다린다. 맵 팩은 게임이
# window.fps1.fetch로 부탁할 때, 나머지는 background가 하나씩 받는다(game/core/asset_pack.gd). print는 서버와 견주는
# 내용 지문이다(game/net/content_print.gd). lightest는 받을 것이 가장 적은 맵: 처음 온 사람에게 먼저 고른다.
PRELOAD = """
const PACK_URLS = %(urls)s;
const PACK_SIZES = %(sizes)s;
window.fps1 = {
  maps: %(maps)s,
  later: %(later)s,
  print: %(print)s,
  lightest: %(lightest)s,
  state: {},
  got: {},
  told: {},
  retryAt: 0,
  fetch(name) {
    if (this.state[name] === 'loading' || this.state[name] === 'ready') return;
    this.state[name] = 'loading';
    this.got[name] = 0;
    (async () => {
      const response = await fetch(PACK_URLS[name]);
      if (response.status === 404) window.fps1Outdated();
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
      this.retryAt = Date.now() + 5000;
    });
  },
  // 게임이 가끔 부른다. 새로 도착한 later 팩을 알려 주고, 한가하면 다음 것을 받기 시작한다.
  // 맵을 받는 동안에는 첫 번째(음악)만 받는다.
  background() {
    const left = this.later.filter((name) => this.state[name] !== 'ready');
    const mapComing = Object.keys(this.state).some(
      (name) => name.startsWith('map_') && this.state[name] === 'loading');
    const busy = left.some((name) => this.state[name] === 'loading');
    const next = left[0];
    if (next && !busy && Date.now() > this.retryAt && (!mapComing || next === 'music')) this.fetch(next);
    const ready = this.later.filter((name) => this.state[name] === 'ready' && !this.told[name]);
    ready.forEach((name) => { this.told[name] = true; });
    return JSON.stringify({ ready, left: left.length });
  },
  // 지금 필요한 것을 줄의 맨 앞으로.
  hurry(name) {
    if (!this.later.includes(name) || this.state[name] === 'ready') return;
    this.later = [name, ...this.later.filter((other) => other !== name)];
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
# 옛 링크는 v/<지난 커밋>/index.html?connect=... 모양이다. 사이트의 뿌리는 그 앞까지고, 모르는 모양이면
# github.io에서는 첫 칸(저장소 이름), 다른 곳에서는 맨 위다.
NOT_FOUND = """<!doctype html>
<meta charset="utf-8">
<title>IRONYARD</title>
<script>
const path = location.pathname;
const inside = path.match(/^(.*?\\/)(?:v|engine|assets)\\//);
const project = location.hostname.endsWith('.github.io') ? path.match(/^\\/[^\\/]+\\//) : null;
const root = inside ? inside[1] : (project ? project[0] : '/');
if (path !== root) location.replace(root + location.search + location.hash);
</script>
<p>This page has moved. <a href="/">Go to the game</a></p>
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


def past_versions(site: Path) -> list[dict]:
    """이전 사이트에 남아 있는 빌드와 그 파일들(새것부터)."""
    listed = site / "versions.json"
    if listed.is_file():
        return json.loads(listed.read_text(encoding="utf-8"))
    # versions.json이 없던 때의 사이트: 빌드가 하나뿐이라 있는 파일이 모두 그 빌드의 것이다.
    # 그 빌드의 페이지(v/<커밋>/index.html)는 남기지 않는다. 옛 링크는 404.html이 첫 페이지로 보낸다.
    files = [path.relative_to(site).as_posix() for folder in ["v", "engine", "assets"]
             for path in sorted((site / folder).rglob("*")) if path.is_file() and path.name != "index.html"]
    found = [path.name for path in (site / "v").glob("*")]
    return [{"version": found[0], "files": files}] if found and files else []


def keep_past(out: Path, site: Path, version: str) -> list[dict]:
    """지난 빌드의 파일을 옮겨 담고, 옮긴 빌드의 목록을 돌려준다."""
    kept = [past for past in past_versions(site) if past["version"] != version][:KEEP - 1]
    for past in kept:
        past["files"] = [relative for relative in past["files"] if (site / relative).is_file()]
        for relative in past["files"]:
            if not (out / relative).exists():
                place(site / relative, out / relative, None, relative)
    return kept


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
    engine_rel = f"engine/{sha(args.export / 'index.wasm')[:16]}"
    version_rel = f"v/{args.version}"
    listed = json.loads((args.packs / "packs.json").read_text(encoding="utf-8"))
    packs = {name: f"assets/{pack['hash'][:16]}.pck" for name, pack in listed["packs"].items()}

    for name in ENGINE_FILES:
        place(args.export / name, out / engine_rel / name, args.reuse, f"{engine_rel}/{name}")
    for name, relative in packs.items():
        place(args.packs / f"{name}.pck", out / relative, args.reuse, relative)
    for name in VERSION_FILES:
        place(args.export / name, out / version_rel / name, None, "")
    backdrop = f"assets/{sha(BACKDROP)[:16]}.jpg"
    shutil.copyfile(BACKDROP, out / backdrop)

    html = (args.export / "index.html").read_text(encoding="utf-8")
    (out / "index.html").write_text(
        page(html, out, engine_rel, version_rel, packs, listed, backdrop), encoding="utf-8")
    (out / "404.html").write_text(NOT_FOUND, encoding="utf-8")
    (out / ".nojekyll").touch()
    files = [path.relative_to(out).as_posix() for folder in ["v", "engine", "assets"]
             for path in sorted((out / folder).rglob("*")) if path.is_file()]
    kept = keep_past(out, args.reuse, args.version) if args.reuse else []
    versions = [{"version": args.version, "files": files}] + kept
    (out / "versions.json").write_text(json.dumps(versions, indent=1), encoding="utf-8")
    print("SITE versions: %s" % ", ".join(entry["version"] for entry in versions))
    report(out, engine_rel, version_rel, packs, listed)


def page(html: str, out: Path, engine_rel: str, version_rel: str, packs: dict, listed: dict,
         backdrop: str) -> str:
    """내보낸 페이지가 사이트의 첫 페이지에서 엔진, 본 팩, 에셋 팩을 찾게 고친다."""
    sizes = {name: (out / relative).stat().st_size for name, relative in packs.items()}
    match = re.search(r"const GODOT_CONFIG = (\{.*?\});", html)
    if not match:
        raise SystemExit("GODOT_CONFIG not found in index.html")
    config = json.loads(match.group(1))
    config["executable"] = f"{engine_rel}/index"
    config["mainPack"] = f"{version_rel}/index.pck"
    config["fileSizes"] = {
        f"{version_rel}/index.pck": (out / version_rel / "index.pck").stat().st_size,
        f"{engine_rel}/index.wasm": (out / engine_rel / "index.wasm").stat().st_size,
        **{packs[name]: sizes[name] for name in BOOT_PACKS},
    }
    html = html.replace(match.group(0), "const GODOT_CONFIG = %s;" % json.dumps(config))
    html = html.replace('<script src="index.js"></script>', f'<script src="{engine_rel}/index.js"></script>')
    for name in VERSION_FILES:
        html = html.replace(f'href="{name}"', f'href="{version_rel}/{name}"')
    anchor = "const engine = new Engine(GODOT_CONFIG);"
    if anchor not in html or f"{engine_rel}/index.js" not in html:
        raise SystemExit("unexpected index.html layout")
    preload = PRELOAD % {
        "urls": json.dumps(packs),
        "sizes": json.dumps(sizes),
        "maps": json.dumps(listed["maps"]),
        "later": json.dumps(listed["later"]),
        "print": json.dumps(listed["print"]),
        "lightest": json.dumps(min(
            listed["maps"], key=lambda name: sum(sizes[pack] for pack in listed["maps"][name]))),
        "boot": json.dumps(BOOT_PACKS),
    }
    html = html.replace(anchor, anchor + preload)
    boot_mb = sum(boot_sizes(out, engine_rel, version_rel, packs).values())
    html = html.replace("const BOOT_MB = 0;", "const BOOT_MB = %d;" % round(boot_mb))
    return html.replace("backdrop.jpg", backdrop)


def sent(path: Path) -> float:
    """GitHub Pages가 gzip으로 보내는 크기(MB)."""
    return len(gzip.compress(path.read_bytes(), 6)) / 1e6


def boot_sizes(out: Path, engine_rel: str, version_rel: str, packs: dict) -> dict:
    return {
        "engine": sent(out / engine_rel / "index.wasm") + sent(out / engine_rel / "index.js"),
        "code and scenes": sent(out / version_rel / "index.pck"),
        **{name: sent(out / packs[name]) for name in BOOT_PACKS},
    }


def report(out: Path, engine_rel: str, version_rel: str, packs: dict, listed: dict) -> None:
    """받는 양을 표로 찍고 예산을 넘으면 실패한다."""
    boot = boot_sizes(out, engine_rel, version_rel, packs)
    per_map = {name: sum(sent(out / packs[pack]) for pack in used if pack not in MATCH_PACKS)
               for name, used in listed["maps"].items()}
    match = sum(sent(out / packs[name]) for name in MATCH_PACKS)
    later = {name: sent(out / packs[name]) for name in listed["later"]}
    sums = {
        "boot": sum(boot.values()),
        "first match": sum(boot.values()) + match + max(per_map.values()),
        "later": sum(later.values()),
    }
    print("SIZE boot %.1f MB: %s" % (sums["boot"], ", ".join("%s %.1f" % item for item in boot.items())))
    print("SIZE maps: %s" % ", ".join("%s %.1f MB" % item for item in per_map.items()))
    print("SIZE soldiers and first guns %.1f MB, first match on the largest map %.1f MB" % (
        match, sums["first match"]))
    print("SIZE behind the menu %.1f MB: %s" % (
        sums["later"], ", ".join("%s %.1f" % item for item in later.items())))
    problems = [f"{name} is over {BUDGET_MB[name]} MB ({size:.1f})"
                for name, size in sums.items() if size > BUDGET_MB[name]]
    problems += [f"{name} is over {BUDGET_MB['map']} MB ({size:.1f})"
                 for name, size in per_map.items() if size > BUDGET_MB["map"]]
    if problems:
        raise SystemExit("size budget: " + "; ".join(problems))


if __name__ == "__main__":
    main()
