"""shell.html에 글꼴을 넣는다: 게임 글꼴에서 영문과 숫자만 남겨 WOFF2(base64)로 페이지에 바로 싣는다.

게임 파일을 받기 전부터 같은 글꼴로 보이고, 요청이 하나도 늘지 않는다(둘 합쳐 약 20 KB).

    python3 tools/web/shell_fonts.py game/ui/fonts tools/web/shell.html
"""

import base64
import io
import re
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

FONTS = {"Shell Display": "Anton-Regular.ttf", "Shell Text": "RobotoCondensed-Bold.ttf"}
LETTERS = [*range(0x20, 0x7F), 0xB7]


def packed(path: str) -> str:
    font = TTFont(path)
    options = subset.Options()
    options.layout_features = ["kern"]
    options.hinting = False
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=LETTERS)
    subsetter.subset(font)
    font.flavor = "woff2"
    out = io.BytesIO()
    font.save(out)
    return base64.b64encode(out.getvalue()).decode()


def main() -> None:
    folder, page = sys.argv[1:3]
    faces = "".join(
        '@font-face { font-family: "%s"; font-weight: 100 900; src: url(data:font/woff2;base64,%s) format("woff2"); }\n'
        % (name, packed(f"{folder}/{file}")) for name, file in FONTS.items())
    html = open(page, encoding="utf-8").read()
    html = re.sub(r"/\* fonts \*/\n.*?/\* end fonts \*/", lambda _: f"/* fonts */\n{faces}/* end fonts */",
                  html, flags=re.S)
    open(page, "w", encoding="utf-8").write(html)


if __name__ == "__main__":
    main()
