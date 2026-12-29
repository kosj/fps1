# 멀티플레이 서버 이미지 (Render 등 컨테이너 호스팅용).
# 내보내기 템플릿(1.2GB) 없이, Godot 실행 파일로 프로젝트를 그대로 화면 없이 돌린다.
FROM debian:bookworm-slim

ARG GODOT_VERSION=4.7-stable
COPY tools/godot.sha512 /tmp/
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl unzip libfontconfig1 \
    && cd /tmp \
    && curl -fsSLO "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" \
    && sha512sum --check --ignore-missing godot.sha512 \
    && unzip -q "Godot_v${GODOT_VERSION}_linux.x86_64.zip" -d /opt \
    && mv "/opt/Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot \
    && rm /tmp/Godot_* \
    && apt-get purge -y curl unzip && apt-get autoremove -y && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY . .
# 리소스를 미리 가져와 둔다(처음 실행할 때 시간이 걸리지 않게). 가져오기는 경고로도 0이 아닌 값을 낼 수 있다.
RUN godot --headless --import > /tmp/import.log 2>&1 || true; \
    test -d .godot/imported || (cat /tmp/import.log && exit 1)
# 접속할 때 견줄 내용 지문도 미리 셈해 둔다. 맵 다섯을 여는 일이라 약한 서버가 깨어날 때마다 하면 몇 초씩 늦는다.
RUN godot --headless --script res://tools/bake_print.gd && test -s .godot/content_print.txt

# 서버는 관리자 권한 없이 돌린다.
RUN useradd --create-home game && chown -R game /app/.godot
USER game

# 호스팅 서비스가 정해 주는 포트($PORT)에서 듣는다. 봇 수는 BOTS, 경기 방식은 GAME_MODE로 바꾼다
# (tdm|dom|kc|hp|ffa|gun|bomb, 기본 rotate는 판마다 돌아가며). 예전 이름 MODE는 쓰지 않는다(호스팅에 남은 MODE=tdm 무시).
# 받을 사람 수는 MAX_PEOPLE(최대 12). 요금제마다 알맞은 수는 docs/server.md에 있다.
# ROOM=1이면 친구끼리 쓰는 방이다: 먼저 들어온 사람이 규칙을 정한다.
ENV PORT=10000 BOTS=5 GAME_MODE=rotate MAX_PEOPLE=12 ROOM=
EXPOSE 10000
# 접속을 받는 중인지. 서버는 WebSocket만 말하므로 문이 열리는지만 본다(이미지에 curl이 없다).
HEALTHCHECK --interval=10s --timeout=5s --start-period=60s \
    CMD ["bash", "-c", "exec 3<>/dev/tcp/127.0.0.1/${PORT}"]
# 새 버전으로 바뀔 때(SIGTERM) 접속한 사람들에게 알리고 끝나게 한다.
CMD ["/app/tools/serve.sh"]
