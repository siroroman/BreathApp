#!/usr/bin/env python3
"""Turns the recordings of the voice into App/Breathnest/Voice/voice-<cue>-<language>.caf (#251).

Takes a folder with `inhale`, `hold`, `exhale`, `get_ready` and `done` as .mp3, .wav or .m4a. Cuts the silence at
both ends, sets the peak to -3 dBFS and writes mono 44.1 kHz 16-bit PCM. Where the recordings come from and under
which terms: docs/product/voice-sources.md. Needs macOS `afconvert`.

    python3 -I scripts/import-voice.py <folder> [language]
"""
import array
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

RATE = 44_100
PEAK = 10 ** (-3 / 20)
SILENCE = 10 ** (-45 / 20)  # relative to the loudest sample
MARGIN = int(RATE * 0.03)  # kept around the speech, so a soft consonant is not clipped
FADE = int(RATE * 0.01)
OUT = Path(__file__).resolve().parent.parent / "App" / "Breathnest" / "Voice"
# Recording name -> cue (`VoiceCue` in BreathnestKit).
CUES = {"get_ready": "get-ready", "inhale": "inhale", "hold": "hold", "exhale": "exhale", "done": "complete"}


def find(folder, name):
    for suffix in (".wav", ".mp3", ".m4a"):
        path = folder / (name + suffix)
        if path.is_file():
            return path
    sys.exit(f"missing recording: {folder / name}.wav, .mp3 or .m4a")


def read(path, work):
    wav = work / "in.wav"
    subprocess.run(
        ["afconvert", "-f", "WAVE", "-d", f"LEI16@{RATE}", "-c", "1", str(path), str(wav)], check=True
    )
    with wave.open(str(wav), "rb") as w:
        samples = array.array("h")
        samples.frombytes(w.readframes(w.getnframes()))
    return samples


def trimmed(samples):
    top = max((abs(x) for x in samples), default=0)
    if top == 0:
        sys.exit("a recording is silent")
    loud = [i for i, x in enumerate(samples) if abs(x) > top * SILENCE]
    part = samples[max(0, loud[0] - MARGIN) : loud[-1] + MARGIN + 1]
    gain = PEAK * 32767 / top
    last = len(part) - 1
    return array.array("h", (int(round(x * gain * min(1.0, i / FADE, (last - i) / FADE))) for i, x in enumerate(part)))


def main():
    if sys.platform != "darwin":
        sys.exit("afconvert is part of macOS: run this script on a Mac")
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    folder = Path(sys.argv[1]).resolve()
    language = sys.argv[2] if len(sys.argv) == 3 else "en"
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        for name, cue in CUES.items():
            wav = work / "out.wav"
            with wave.open(str(wav), "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(RATE)
                w.writeframes(trimmed(read(find(folder, name), work)).tobytes())
            target = OUT / f"voice-{cue}-{language}.caf"
            subprocess.run(
                ["afconvert", "-f", "caff", "-d", f"LEI16@{RATE}", "-c", "1", str(wav), str(target)], check=True
            )
            print(f"wrote {target}")


if __name__ == "__main__":
    main()
