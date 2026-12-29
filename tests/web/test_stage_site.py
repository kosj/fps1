"""배포를 여러 번 겹쳐 했을 때 사이트가 깨지지 않는지 본다(tools/web/stage_site.py). 가짜 빌드라 몇 초면 끝난다.

    python3 tests/web/test_stage_site.py

보는 것: 첫 페이지와 거기 적힌 파일이 모두 있다, 지난 빌드의 탭이 받을 파일이 남아 있다, 오래된 것은 지워진다,
versions.json이 없던 예전 사이트 위에도 배포된다, 옛 링크를 뿌리로 보내는 404.html이 있다.
"""

import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/web"))
import stage_site  # noqa: E402

PAGE = """<html><head><link rel="icon" href="index.icon.png"></head><body>
<script src="index.js"></script><script>
const GODOT_CONFIG = {"executable":"index","fileSizes":{}};
const BOOT_MB = 0;
const engine = new Engine(GODOT_CONFIG);
</script></body></html>"""


class Deploys(unittest.TestCase):
    def setUp(self):
        self.temp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.temp)

    def deploy(self, version: str, previous: Path | None, engine="engine", harbor="harbor") -> Path:
        """engine과 harbor(맵 팩의 내용)를 바꾸면 그 파일이 바뀐 빌드다."""
        export, packs, out = (self.temp / f"{version}-{part}" for part in ["web", "packs", "site"])
        for folder in [export, packs]:
            folder.mkdir()
        for name in stage_site.ENGINE_FILES + stage_site.VERSION_FILES:
            (export / name).write_text(f"{name} {engine if name in stage_site.ENGINE_FILES else version}")
        (export / "index.html").write_text(PAGE)
        contents = {"heavy": "heavy", "light": "light", "map_harbor": harbor, "music": "music"}
        for name, text in contents.items():
            (packs / f"{name}.pck").write_text(text)
        listed = {name: {"hash": stage_site.hashlib.sha256(text.encode()).hexdigest(), "size": len(text)}
                  for name, text in contents.items()}
        (packs / "packs.json").write_text(
            json.dumps({"packs": listed, "maps": {"harbor": ["heavy", "map_harbor"]}, "later": ["music"],
                        "print": f"print-of-{version}"}))
        command = [sys.executable, "tools/web/stage_site.py", "--export", export, "--packs", packs,
                   "--version", version, "--out", out]
        if previous:
            command += ["--reuse", previous]
        subprocess.run(command, cwd=ROOT, check=True, capture_output=True)
        return out

    def files_of(self, site: Path) -> set[str]:
        """첫 페이지가 가리키는 파일."""
        html = (site / "index.html").read_text()
        return set(re.findall(r'(?:v|engine|assets)/[\w./]+\.(?:pck|js|wasm|png|jpg)', html))

    def assert_whole(self, site: Path, files: set[str]):
        self.assertGreaterEqual(len(files), 8)
        self.assertEqual([], [name for name in sorted(files) if not (site / name).is_file()])

    def test_every_deploy_serves_its_page_from_the_root(self):
        site = self.deploy("aaa", None)
        self.assert_whole(site, self.files_of(site))
        html = (site / "index.html").read_text()
        self.assertNotIn("location.replace", html)
        self.assertNotIn("../", html)
        self.assertIn('lightest: "harbor"', html)

    def test_each_page_tells_the_server_its_own_content(self):
        """열려 있던 탭은 옛 지문을, 새 페이지는 새 지문을 말한다. 서버가 이것으로 옛 탭을 알아본다."""
        old = self.deploy("aaa", None)
        page = (old / "index.html").read_text()
        new = self.deploy("bbb", old)
        self.assertIn('print: "print-of-aaa"', page)
        self.assertIn('print: "print-of-bbb"', (new / "index.html").read_text())

    def test_open_tabs_survive_the_next_two_deploys(self):
        sites = [self.deploy("aaa", None)]
        first = self.files_of(sites[0])
        for number, version in enumerate(["bbb", "ccc", "ddd"]):
            sites.append(self.deploy(version, sites[-1], engine=version, harbor=version))
            self.assert_whole(sites[-1], self.files_of(sites[-1]))
        for site in sites[1:stage_site.KEEP]:
            self.assert_whole(site, first)
        last = sites[-1]
        self.assertEqual(["ddd", "ccc", "bbb"],
                         [entry["version"] for entry in json.loads((last / "versions.json").read_text())])
        # 아무 빌드도 쓰지 않는 것은 지워진다. 여전히 쓰는 것(바뀌지 않은 팩)은 남는다.
        gone = {name for name in first if not (last / name).is_file()}
        self.assertTrue(any(name.startswith("v/aaa/") for name in gone))
        self.assertTrue(any(name.startswith("engine/") for name in gone))
        self.assertLess(len(gone), len(first))

    def test_deploying_the_same_commit_again_changes_nothing(self):
        site = self.deploy("aaa", None)
        shutil.move(self.temp / "aaa-web", self.temp / "old-web")
        shutil.move(self.temp / "aaa-packs", self.temp / "old-packs")
        site = site.rename(self.temp / "before")
        again = self.deploy("aaa", site)
        self.assertEqual((site / "versions.json").read_text(), (again / "versions.json").read_text())
        self.assertEqual((site / "index.html").read_text(), (again / "index.html").read_text())

    def test_the_old_layout_is_carried_over(self):
        old = self.deploy("aaa", None)
        (old / "versions.json").unlink()
        shutil.move(old / "index.html", old / "v/aaa/index.html")
        (old / "index.html").write_text('<script>location.replace("v/aaa/index.html")</script>')
        new = self.deploy("bbb", old, harbor="new harbor")
        # 열려 있던 탭은 마저 받고, 옛 링크(v/aaa/index.html)는 404.html이 뿌리로 보낸다.
        self.assertTrue((new / "v/aaa/index.pck").is_file())
        self.assertFalse((new / "v/aaa/index.html").exists())
        packs = {path.read_text() for path in (new / "assets").glob("*.pck")}
        self.assertLessEqual({"harbor", "new harbor"}, packs)

    def test_old_links_find_the_root(self):
        """404.html의 스크립트를 그대로 돌려 본다(node가 있을 때)."""
        site = self.deploy("aaa", None)
        script = re.search(r"<script>(.*?)</script>", (site / "404.html").read_text(), re.S).group(1)
        cases = {
            ("kosj.github.io", "/fps1/v/1234567/index.html", "?connect=wss://x"): "/fps1/?connect=wss://x",
            ("kosj.github.io", "/fps1/v/1234567/", ""): "/fps1/",
            ("kosj.github.io", "/fps1/assets/gone.pck", ""): "/fps1/",
            ("kosj.github.io", "/fps1/typo", "?custom=A4"): "/fps1/?custom=A4",
            ("127.0.0.1", "/v/local/index.html", ""): "/",
            ("127.0.0.1", "/", ""): "",
        }
        for (host, path, query), wanted in cases.items():
            harness = """const location = {hostname: %s, pathname: %s, search: %s, hash: '',
                replace(to) { this.went = to; }}; (() => { %s })(); console.log(location.went ?? '');"""
            code = harness % (json.dumps(host), json.dumps(path), json.dumps(query), script)
            try:
                got = subprocess.run(["node", "-e", code], check=True, capture_output=True, text=True)
            except FileNotFoundError:
                self.skipTest("node is not installed")
            self.assertEqual(wanted, got.stdout.strip(), (host, path))


if __name__ == "__main__":
    unittest.main()
