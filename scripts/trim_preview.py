#!/usr/bin/env python3
"""앱 미리보기 원본(raw.mov)을 App Store 규격(28초, 886×1920, 30fps, 무음 오디오)으로 다듬는다.

UI 시험은 요소를 찾느라 화면이 멈춰 있는 시간이 길다(원본 270초 중 대부분).
한꺼번에 빠르게 돌리면 움직이는 장면까지 휙휙 지나가서, 멈춘 구간만 HOLD초로 줄이고
그래도 길면 남은 것을 고르게 빠르게 돌린다. 마지막에 확인용 프레임 시트를 만든다.

쓰는 법: trim_preview.py raw.mov 출력폴더
"""
import re
import subprocess
import sys

HOLD = 2.4      # 멈춘 화면을 이만큼만 남긴다(배속 뒤에도 읽을 틈이 남게)
TARGET = 28.0   # App Store 상한 30초보다 조금 짧게
LEAD = 4.0      # 녹화 앞부분(앱이 뜨는 중)은 버린다


def duration(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                          "-of", "csv=p=0", path], capture_output=True, text=True, check=True)
    return float(out.stdout.strip())


def freezes(path):
    """멈춘 구간 [(시작, 끝)]. 시뮬레이터 녹화는 바뀐 프레임만 담아서 먼저 30fps로 고르게 편다."""
    log = subprocess.run(["ffmpeg", "-hide_banner", "-i", path, "-vf",
                          "fps=30,freezedetect=n=0.002:d=0.8", "-map", "0:v", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    starts = [float(x) for x in re.findall(r"freeze_start: ([\d.]+)", log)]
    ends = [float(x) for x in re.findall(r"freeze_end: ([\d.]+)", log)]
    return list(zip(starts, ends + [None] * (len(starts) - len(ends))))


def main(src, outdir):
    total = duration(src)
    keep, cur = [], LEAD
    for s, e in freezes(src):
        e = total if e is None else e
        if e <= LEAD:
            continue
        s = max(s, LEAD)
        if s > cur:
            keep.append((cur, s))                 # 움직이는 구간은 그대로
        keep.append((s, min(e, s + HOLD)))        # 멈춘 구간은 앞부분만
        cur = e
    if cur < total:
        keep.append((cur, total))
    kept = sum(b - a for a, b in keep)
    speed = max(1.0, kept / TARGET)
    print(f"원본 {total:.1f}초 → 멈춤 줄여 {kept:.1f}초 → 배속 {speed:.2f}")

    sel = "+".join(f"between(t,{a:.3f},{b:.3f})" for a, b in keep)
    vf = (f"fps=30,select='{sel}',setpts=N/30/TB/{speed:.4f},"
          "fps=30,scale=886:1920,format=yuv420p")
    out = f"{outdir}/app-preview.mp4"
    subprocess.run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", src,
                    "-f", "lavfi", "-i", "anullsrc=channel_layout=stereo:sample_rate=44100",
                    "-filter:v", vf, "-c:v", "libx264", "-profile:v", "high", "-level", "4.0",
                    "-b:v", "10M", "-c:a", "aac", "-b:a", "256k", "-shortest", "-t", f"{TARGET + 1}",
                    "-movflags", "+faststart", out], check=True)
    # 확인용: 2초마다 한 장, 7×2 시트
    subprocess.run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", out, "-vf",
                    "fps=1/2,scale=220:-1,tile=7x2:padding=6:color=white", "-frames:v", "1",
                    f"{outdir}/sheet.png"], check=True)
    print(f"결과 {duration(out):.1f}초")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
