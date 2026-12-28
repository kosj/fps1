"""CHANGELOG.md에서 한 버전의 절을 꺼낸다(.github/workflows/build.yml의 release가 릴리스 설명으로 쓴다).

    python3 tools/release_notes.py CHANGELOG.md v1.2

절의 제목이 "## v1.2"로 시작해야 한다(뒤에 날짜나 이름이 붙어도 된다). 없거나 비어 있으면 실패한다.
"""

import re
import sys
from pathlib import Path


def section(text: str, version: str) -> str:
    found = re.search(rf"^## {re.escape(version)}(?=\s|$)[^\n]*\n(.*?)(?=^## |\Z)", text, re.S | re.M)
    return found.group(1).strip() if found else ""


if __name__ == "__main__":
    notes = section(Path(sys.argv[1]).read_text(encoding="utf-8"), sys.argv[2])
    if not notes:
        raise SystemExit(f"{sys.argv[1]} has no section called '## {sys.argv[2]}'")
    print(notes)
