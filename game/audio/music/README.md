# 음악

모두 VARCO Sound 음악 생성으로 만든 연주곡이다. 원본 ID와 넣은 글은 `tools/audio/SOURCES.md`에 있다.

| 파일 | 내용 | 만드는 법 |
|---|---|---|
| menu_loop | 시작 화면. 어둡고 긴장감 있는 현대 군사 액션, 100 BPM, A 단조, 92초 반복. 약 3분짜리 결과에서 앞뒤 4초의 스펙트럼이 가장 닮은 36.05~128.15초를 골라 끝 다음 1.5초를 처음에 겹쳤다 | `tools/audio/loop_music.py` |
| tension | 마지막 1분. 120 BPM, D 단조, 28초 반복. 원본에서 숨을 고르는 여덟째 마디를 빼고 일곱 마디짜리 악절 둘을 이어, 도중에 처지지 않는다. 끝이 가까울수록 커진다(`announcer.gd`) | `tools/audio/make_world.py` |
| victory / defeat | 판 결과(6초). 승리는 원본의 마지막 마침 화음, 패배는 원본의 첫 악구다 | `tools/audio/make_world.py` |
| round_won / round_lost / draw | 라운드 결과와 무승부(1.6~2.2초). 같은 원본의 다른 자리: 마지막 화음, 첫 화음, 북소리. 작은 스피커에서도 들리게 300 Hz 위를 키웠다 | `tools/audio/make_world.py` |
