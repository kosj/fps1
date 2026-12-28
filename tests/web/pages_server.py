"""GitHub Pages처럼 사이트를 내주는 작은 서버: 저장소 이름의 하위 경로에 놓고, 없는 주소에는 404.html을 404로 준다.

    python3 tests/web/pages_server.py <사이트 폴더> <포트> [하위 경로=/fps1/]

요청마다 "GET 경로 상태"를 표준 출력에 남긴다.
"""

import sys
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


class Pages(SimpleHTTPRequestHandler):
    site = Path(".")
    base = "/fps1/"

    def translate_path(self, path: str) -> str:
        clean = path.split("?", 1)[0].split("#", 1)[0]
        if not clean.startswith(self.base):
            return str(self.site / "no such file")
        return super().translate_path("/" + clean[len(self.base):])

    def send_error(self, code, message=None, explain=None):
        page = self.site / "404.html"
        if code != 404 or not page.is_file():
            super().send_error(code, message, explain)
            return
        body = page.read_bytes()
        self.send_response(404)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def log_request(self, code="-", size="-"):
        print(self.command, self.path, int(code), flush=True)

    def log_message(self, *args):
        pass


def main() -> None:
    # 심볼릭 링크를 주면 요청마다 따라가므로, 링크를 바꿔 새 배포를 흉내 낼 수 있다.
    Pages.site = Path(sys.argv[1]).absolute()
    if len(sys.argv) > 3:
        Pages.base = sys.argv[3]
    handler = lambda *args: Pages(*args, directory=str(Pages.site))
    ThreadingHTTPServer(("127.0.0.1", int(sys.argv[2])), handler).serve_forever()


if __name__ == "__main__":
    main()
