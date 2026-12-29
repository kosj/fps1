#!/usr/bin/env python3
"""아나운서 음성을 만든다: 여러 줄을 한 번에 읽힌 원본을 줄마다 자르고, 같은 무전 처리와 음량을 준다.

  python3 tools/audio/make_voice.py <원본 폴더> game/audio/voice [--check <whisper 모델 폴더>]

원본은 VARCO Sound의 varco_text_to_speech(목소리 David)로 만든 WAV다. BATCHES는 emotion neutral로 읽힌
차분한 교신이고, ACTED는 angry, happy, sad로 읽힌 외침이다. 표의 글을 그대로 넣으면 다시 만들 수 있다(한 번에
200자까지. ACTED는 새로 만들면 자를 자리도 다시 재야 한다). 목소리를 바꾸려면 모든 묶음을 새로 만든다.
필요한 것: numpy, scipy, soundfile, praat-parselmouth, ffmpeg. --check는 sherpa-onnx의
whisper base.en으로 원본을 받아써 대본과 맞는지 본다(무료, 이 컴퓨터에서 돈다).
"""
import argparse
import re
import subprocess
import sys
from pathlib import Path

import numpy as np
import parselmouth
import soundfile
from parselmouth.praat import call
from scipy import signal

RATE = 32000
# 원본 파일 이름의 앞부분: [(파일 이름, 대사)...]. 순서가 읽는 순서다. 이름이 없는 줄은 쓰지 않는다.
BATCHES = {
    "David_Eliminate": [
        (None, "Eliminate the enemy."), (None, "Secure the objectives."),
        (None, "Collect enemy tags."), (None, "Hold the hardpoint."),
        (None, "Free for all."), (None, "Gun game."), (None, "Survive."),
        (None, "Victory."), (None, "Defeat."), (None, "Draw."),
        (None, "One minute remaining."), (None, "Thirty seconds left."), (None, "Ten seconds.")],
    "David_Alpha": [
        ("zone_a_taken", "Alpha secured."), ("zone_b_taken", "Bravo secured."),
        ("zone_c_taken", "Charlie secured."), ("zone_a_lost", "Alpha lost."),
        ("zone_b_lost", "Bravo lost."), ("zone_c_lost", "Charlie lost."),
        ("zone_all", "We hold all objectives."), ("hill_online", "Hardpoint online."),
        ("hill_moving", "Hardpoint moving."), ("hill_contested", "Hardpoint contested."),
        ("hill_taken", "Hardpoint secured."), ("hill_lost", "Hardpoint lost.")],
    "David_Overtime": [
        (None, "Overtime."), (None, "Match point."),
        (None, "Enemy match point."), ("lead_taken", "Lead taken."),
        ("lead_lost", "Lead lost."), ("zone_taken", "Objective secured."),
        ("zone_lost", "Objective lost."), ("tag_confirmed", "Kill confirmed."),
        ("tag_denied", "Kill denied."), ("last_life", "Last life."),
        ("final_weapon", "Final weapon."), ("demoted", "Demoted."), ("get_ready", "Get ready.")],
    "David_UAV": [
        ("uav_ready", "UAV ready."), ("counter_uav_ready", "Counter UAV ready."),
        ("airstrike_ready", "Airstrike ready."), ("uav_friendly", "Friendly UAV online."),
        ("uav_enemy", "Enemy UAV spotted."),
        ("counter_uav_friendly", "Friendly counter UAV online."),
        ("counter_uav_enemy", "Enemy counter UAV online."),
        ("airstrike_friendly", "Friendly airstrike inbound."),
        ("airstrike_enemy", "Enemy airstrike, take cover.")],
    "David_Wave": [
        ("wave_start", "Wave incoming."), ("wave_cleared", "Wave cleared."),
        ("wave_final", "Final wave."), ("wave_boss", "Juggernaut incoming."),
        ("wave_rush", "Fast attack incoming.")],
    "David_Survive": [
        (None, "Survive the infection."), (None, "Eliminate their team."),
        ("outbreak", "Infection started."), ("infected", "You are infected."),
        ("last_survivor", "One survivor left."), ("round_won", "Round won."),
        ("round_lost", "Round lost."), ("round_next", "Next round.")],
    # 수류탄 경고와, 자주 나오는 말의 다른 표현(이름 뒤에 _2. announcer.gd의 TAKES가 번갈아 고른다).
    "David_Grenade": [
        ("grenade", "Grenade!"), ("grenade_2", "Grenade, move!"),
        ("zone_a_taken_2", "We have Alpha."), ("zone_b_taken_2", "We have Bravo."),
        ("zone_c_taken_2", "We have Charlie."), ("zone_a_lost_2", "Enemy has Alpha."),
        ("zone_b_lost_2", "Enemy has Bravo."), ("zone_c_lost_2", "Enemy has Charlie."),
        ("hill_taken_2", "Hardpoint is ours."), ("hill_lost_2", "Enemy has the hardpoint."),
        ("round_draw", "Round draw.")],
    "David_Tag": [
        ("tag_confirmed_2", "Tag collected."), ("tag_denied_2", "Tag denied."),
        ("lead_taken_2", "We took the lead."), ("lead_lost_2", "We lost the lead."),
        ("uav_ready_2", "UAV is ready."), ("uav_friendly_2", "Our UAV is up."),
        ("uav_enemy_2", "Enemy UAV overhead."), ("airstrike_enemy_2", "Airstrike, get down!"),
        ("wave_start_2", "Wave inbound."), ("wave_cleared_2", "Area clear."),
        ("round_won_2", "We took that round."), ("round_lost_2", "They took it.")],
    "David_Resupply": [
        ("resupply_ready", "Resupply ready."), ("carpet_ready", "Carpet strike ready."),
        (None, "Resupply is ready."), (None, "Carpet strike available.")],
}
# 외치는 말. (파일 이름, 대사, 원본에서의 시작과 끝 초). medal_로 시작하는 것은 medals.gd의 이름과 같다.
ACTED = {
    "David_Double": [  # angry
        ("medal_double_kill", "Double kill!", 0.32, 1.14), ("medal_triple_kill", "Triple kill!", 1.40, 2.42),
        ("medal_fury_kill", "Fury kill!", 2.66, 3.50), ("medal_frenzy_kill", "Frenzy kill!", 3.66, 4.80),
        ("medal_super_kill", "Super kill!", 4.88, 5.88), ("medal_first_blood", "First blood!", 6.38, 7.13),
        ("medal_revenge", "Revenge!", 7.72, 8.60), ("medal_kingslayer", "Kingslayer!", 9.18, 10.05),
        ("medal_bloodthirsty", "Bloodthirsty!", 10.62, 11.56), ("medal_merciless", "Merciless!", 11.96, 12.73),
        ("medal_ruthless", "Ruthless!", 13.08, 13.83), ("medal_relentless", "Relentless!", 14.07, 15.10),
        ("medal_brutal", "Brutal!", 15.64, 16.25)],
    "David_Victory": [  # happy
        ("victory", "Victory! Outstanding work!", 0.16, 3.07),
        ("victory_2", "Mission accomplished! That's a win!", 3.27, 5.90)],
    "David_Defeat": [  # sad
        ("defeat", "Defeat. We'll take the next one.", 0.08, 2.48),
        ("defeat_2", "We lost this fight. Regroup, and hit back.", 3.52, 6.33),
        ("draw", "A draw. Nobody wins this one.", 7.38, 10.05)],
    "David_Match": [  # angry
        ("match_point", "Match point! Finish it!", 0.18, 2.03),
        ("match_point_2", "One last push! This is match point!", 2.11, 5.13),
        ("enemy_match_point", "Enemy match point! Hold them off!", 5.91, 7.99),
        ("enemy_match_point_2", "They're about to win! Stop them!", 8.42, 10.56),
        ("overtime", "Overtime! This is it!", 11.32, 12.73),
        ("overtime_2", "Overtime! Leave nothing behind!", 13.28, 15.68)],
    "David_Sixty": [  # angry
        ("one_minute", "Sixty seconds left!", 0.22, 1.61),
        ("thirty_seconds", "Thirty seconds, keep moving!", 3.72, 5.50),
        ("ten_seconds", "Ten seconds, hold on!", 7.09, 8.75), ("bomb_planted", "Bomb planted!", 10.22, 11.17),
        ("bomb_defused", "Bomb defused!", 12.63, 13.49), ("attack", "Attack the objective!", 14.60, 15.83),
        ("defend", "Defend the objective!", 16.85, 18.19)],
    # 남은 시간의 다른 표현도 외친다. 한쪽만 침착하면 판마다 다른 사람이 말하는 것 같다.
    "David_Ten": [  # angry
        ("ten_seconds_2", "Ten seconds! Make them count!", 0.20, 2.52),
        ("thirty_seconds_2", "Thirty seconds! Push now!", 3.40, 5.20),
        ("one_minute_2", "One minute left! Keep the pressure on!", 5.84, 8.55)],
    "David_One_life": [  # angry
        ("start_bomb", "One life each! Plant the bomb, or stop them!", 0.20, 3.57)],
    "David_Weapons": [  # angry
        ("start_tdm", "Weapons free! Eliminate the enemy!", 0.31, 2.66),
        ("start_dom", "Move out! Secure the objectives!", 3.18, 5.75),
        ("start_kc", "Take them down! Collect their tags!", 6.32, 8.85),
        ("start_hp", "Go! Take the hardpoint!", 9.55, 11.43),
        ("start_surv", "Hold your ground! Survive!", 12.00, 14.48)],
    "David_Free": [  # angry
        ("start_ffa", "Free for all! Trust no one!", 0.14, 2.45),
        ("start_gun", "Gun game! New kill, new weapon!", 3.43, 5.93),
        ("start_inf", "The infection is spreading! Stay alive!", 6.79, 9.25),
        ("start_elim", "One life each! Eliminate their team!", 10.13, 12.56)],
}
# 외치는 말은 원본이 두 배쯤 높다. 침착한 말과 같은 사람으로 들리게 가운데를 끌어내리되(원본의 높이 차이는 이
# 지수만큼 남긴다), 말의 오르내림은 그대로 둔다. 문장 사이의 쉼은 이 길이(초)로 줄인다.
CALM_HZ = 105.0
ACTED_LIFT = 0.55
ACTED_PAUSE = 0.16
# 침착한 교신으로 들리게: 줄마다 높이의 가운데를 맞추고, 오르내림을 줄이고, 울림통을 조금 키운다.
PITCH_HZ = 98.0
PITCH_RANGE = 0.75
FORMANT = 0.96
# 가장 큰 400 ms의 음량(BS.1770, 모노 한 채널)과 트루 피크 한도.
TARGET_LUFS = -17.0
PEAK_DB = -2.0
GAP = 0.35


def loudest(x):
    """가장 큰 400 ms의 K 가중 음량(LUFS)."""
    n = len(x) + RATE
    # K 가중 필터의 계수는 48 kHz 기준이다. 아날로그 주파수로 맞춰 다른 표본율에도 쓴다.
    z = np.exp(-2j * np.pi * np.fft.rfftfreq(n, 1 / RATE) / 48000)
    shelf = (1.53512485958697 - 2.69169618940638 * z + 1.19839281085285 * z * z) / (
        1 - 1.69065929318241 * z + 0.73248077421585 * z * z)
    high = (1 - 2 * z + z * z) / (1 - 1.99004745483398 * z + 0.99007225036621 * z * z)
    power = np.fft.irfft(np.fft.rfft(x, n) * shelf * high, n) ** 2
    width = int(RATE * 0.4)
    total = np.cumsum(np.concatenate([np.zeros(width), power, np.zeros(width)]))
    return -0.691 + 10 * np.log10((total[width:] - total[:-width]).max() / width + 1e-12)


def read(path):
    x, rate = soundfile.read(path, always_2d=True)
    return signal.resample_poly(x.mean(axis=1), RATE, rate)


def segments(x, count):
    """말 사이의 무음을 찾아 count개로 나눈다. 쉼표의 짧은 쉼은 가장 가까운 것끼리 붙인다."""
    step = int(RATE * 0.005)
    level = np.sqrt((x[:len(x) // step * step].reshape(-1, step) ** 2).mean(axis=1) + 1e-12)
    loud = np.flatnonzero(level > np.percentile(level, 99) * 10 ** (-38 / 20))
    cuts = np.flatnonzero(np.diff(loud) > 28)
    parts = [[loud[a], loud[b]] for a, b in zip(np.append(0, cuts + 1), np.append(cuts, len(loud) - 1))]
    parts = [p for p in parts if p[1] - p[0] > 20]
    while len(parts) > count:
        gaps = [parts[i + 1][0] - parts[i][1] for i in range(len(parts) - 1)]
        i = int(np.argmin(gaps))
        parts[i:i + 2] = [[parts[i][0], parts[i + 1][1]]]
    if len(parts) != count:
        sys.exit("원본에서 %d줄을 찾아야 하는데 %d줄이다" % (count, len(parts)))
    return [(max(0, a * step - int(0.03 * RATE)), b * step + int(0.09 * RATE)) for a, b in parts]


def calm(x):
    sound = parselmouth.Sound(x, RATE)
    pitch = call(sound, "To Pitch", 0.0, 60, 300)
    if call(pitch, "Count voiced frames") < 5:
        return x
    out = call(sound, "Change gender", 60, 300, FORMANT, PITCH_HZ, PITCH_RANGE, 1.0)
    return out.values[0]


def acted(x):
    """외친 말을 침착한 말과 같은 목소리로: 높이의 가운데와 울림통만 옮기고 오르내림은 남긴다."""
    sound = parselmouth.Sound(x, RATE)
    heights = sound.to_pitch_ac(pitch_floor=75, pitch_ceiling=600).selected_array["frequency"]
    middle = float(np.median(heights[heights > 0]))
    goal = PITCH_HZ * (max(middle, CALM_HZ) / CALM_HZ) ** ACTED_LIFT
    return call(sound, "Change gender", 75, 600, FORMANT, goal, 1.0, 1.0).values[0]


def tighten(x):
    """문장 사이의 긴 쉼을 ACTED_PAUSE로 줄인다."""
    step = RATE // 100
    level = np.sqrt((x[:len(x) // step * step].reshape(-1, step) ** 2).mean(axis=1))
    loud = np.flatnonzero(level > level.max() * 10 ** (-32 / 20))
    keep = np.ones(len(x), bool)
    for a, b in zip(loud, loud[1:]):
        spare = (b - a) * step - int(ACTED_PAUSE * RATE)
        if spare > 0:
            begin = a * step + int(ACTED_PAUSE * RATE * 0.6)
            keep[begin:begin + spare] = False
            # 이은 자리가 튀지 않게 앞뒤 5 ms를 줄였다 키운다.
            edge = RATE // 200
            x[begin - edge:begin] *= np.linspace(1, 0, edge)
            x[begin + spare:begin + spare + edge] *= np.linspace(0, 1, edge)
    return x[keep]


def radio(x):
    """무전 처리: 대역을 좁히고, 말소리를 또렷하게, 고르게 누르고, 살짝 찌그러뜨린다."""
    x = signal.sosfilt(signal.butter(4, 170, "highpass", fs=RATE, output="sos"), x)
    x = signal.sosfilt(signal.butter(4, 6800, "lowpass", fs=RATE, output="sos"), x)
    band = signal.sosfilt(signal.butter(2, [1500, 4200], "bandpass", fs=RATE, output="sos"), x)
    x = x + 0.6 * band
    slow = signal.butter(1, 18, fs=RATE, output="sos")
    level = np.sqrt(np.maximum(signal.sosfiltfilt(slow, x * x), 1e-9))
    x = x * np.minimum(1.0, (0.35 * level.max() / level)) ** 0.55
    x = x / np.abs(x).max()
    return np.tanh(1.8 * x) / np.tanh(1.8)


def level(x):
    x = x * 10 ** ((TARGET_LUFS - loudest(x)) / 20)
    peak = np.abs(signal.resample_poly(x, 4, 1)).max()
    limit = 10 ** (PEAK_DB / 20)
    if peak > limit:
        # 넘는 부분만 부드럽게 누른다.
        knee = limit * 0.7
        over = np.abs(x) > knee
        x[over] = np.sign(x[over]) * (
            knee + (limit * 0.97 - knee) * np.tanh((np.abs(x[over]) - knee) / (limit - knee)))
    return x


def save(x, path):
    fade_in, fade_out = int(0.008 * RATE), int(0.05 * RATE)
    x[:fade_in] *= np.linspace(0, 1, fade_in)
    x[-fade_out:] *= np.linspace(1, 0, fade_out) ** 2
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f64le", "-ar", str(RATE), "-ac", "1", "-i", "-",
         "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact",
         "-c:a", "libvorbis", "-q:a", "2", str(path)], input=x.tobytes(), check=True)


def words(text):
    text = text.lower().replace("30", "thirty").replace("10", "ten").replace("hard point", "hardpoint").replace("60", "sixty")
    text = text.replace("over time", "overtime").replace("king slayer", "kingslayer")
    # 소리가 같은 말은 같은 것으로 본다.
    text = text.replace("air strike", "airstrike").replace("round one", "round won")
    text = text.replace("infections started", "infection started")
    return re.sub(r"[^a-z ]+", " ", text).split()


def transcribe(model, x):
    import sherpa_onnx
    base = str(next(Path(model).glob("*-encoder.int8.onnx"))).replace("encoder.int8.onnx", "")
    reader = sherpa_onnx.OfflineRecognizer.from_whisper(
        encoder=base + "encoder.int8.onnx", decoder=base + "decoder.int8.onnx",
        tokens=base + "tokens.txt", num_threads=2)
    stream = reader.create_stream()
    stream.accept_waveform(16000, signal.resample_poly(x, 16000, RATE).astype(np.float32))
    reader.decode_stream(stream)
    return stream.result.text


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path)
    parser.add_argument("target", type=Path)
    parser.add_argument("--check")
    parser.add_argument("--only", default="", help="이 앞부분으로 시작하는 묶음만")
    args = parser.parse_args()
    wrong = 0
    print("| file | line | s | LUFS (400 ms) | peak dBFS |\n|---|---|---|---|---|")
    for prefix, lines in list(BATCHES.items()) + list(ACTED.items()):
        if not prefix.startswith(args.only):
            continue
        x = read(next(iter(sorted(args.source.glob(prefix + "*.wav")))))
        if prefix in ACTED:
            cuts = [(int(row[2] * RATE), int(row[3] * RATE)) for row in lines]
        else:
            cuts = segments(x, len(lines))
        made = []
        for row, (a, b) in zip(lines, cuts):
            y = tighten(acted(x[a:b])) if prefix in ACTED else calm(x[a:b])
            y = level(radio(y))
            made += [y, np.zeros(int(GAP * RATE))]
            if row[0] is None:
                continue
            save(y, args.target / (row[0] + ".ogg"))
            print("| %s | %s | %.2f | %.1f | %.1f |" % (
                row[0], row[1], len(y) / RATE, loudest(y), 20 * np.log10(np.abs(y).max())))
        if args.check:
            # 처리가 끝난 소리를 다시 이어 붙여 받아쓴다(짧은 한 줄만 주면 받아쓰기가 헛돈다).
            heard = words(transcribe(args.check, np.concatenate(made)))
            asked = [w for row in lines for w in words(row[1])]
            wrong += heard != asked
            print("%s %s: %s" % ("OK" if heard == asked else "DIFFERENT", prefix, " ".join(heard)))
    sys.exit(1 if wrong else 0)


if __name__ == "__main__":
    main()
