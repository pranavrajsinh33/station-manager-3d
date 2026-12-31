"""Render offline speech with kokoro-onnx 0.5.0, soundfile and Kokoro v1.0."""
import ast
import hashlib
from multiprocessing import Pool
from pathlib import Path
import re
import sys

import numpy as np
import onnxruntime as ort
import soundfile as sf
from kokoro_onnx import Kokoro

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "Audio/Tutorial"
WORDS = {
    "L101": "L one oh one", "VB22": "V B twenty two", "VB28": "V B twenty eight",
    "G701": "G seven oh one", "EX12": "E X twelve", "05:00": "five A M",
    "1×": "one times speed", "2×": "double speed", "WASD": "W A S D",
    "RST": "reset", "DN": "down", "UP": "up", "CAM": "cam", "SFX": "sound effects",
    "MEMU": "may moo", "3D": "three D", "+": "plus", "−": "minus",
    "after #": "after the hash sign", "#": "number ", "’": "'",
    "Vande Bharat": "Vun day Bhaarat", "Tejas": "Tay jus", "Gatimaan": "Guh ti maan",
}


def dialog():
    for line in (ROOT / "Scripts/UI/Tutorial.gd").read_text().splitlines():
        if not re.match(r"\s*await _(tap|read|watch)\(", line):
            continue
        call = ast.parse(line.strip().removeprefix("await "), mode="eval").body
        if call.func.id == "_watch":
            topic, message = "Watch the movement", call.args[1].value
            text = message
        else:
            topic, message = call.args[1].value, call.args[2].value
            text = topic + (" " if topic.endswith("?") else ". ") + message
        key = hashlib.sha256((topic + "\n" + message).encode()).hexdigest()[:16]
        for original, spoken in WORDS.items():
            text = text.replace(original, spoken)
        yield key, re.sub(r"\bP([1-8])\b", r"platform \1", text)


def initialize(directory):
    global narrator
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = 2
    opts.inter_op_num_threads = 1
    session = ort.InferenceSession(str(directory / "kokoro-v1.0.int8.onnx"), opts,
                                   providers=["CPUExecutionProvider"])
    narrator = Kokoro.from_session(session, str(directory / "voices-v1.0.bin"))


def render(item):
    key, text = item
    samples, rate = narrator.create(text, voice="af_heart", speed=1.04, lang="en-us")
    samples *= 0.84 / max(0.1, np.max(np.abs(samples)))
    sf.write(OUT / (key + ".ogg"), samples, rate, format="OGG", subtype="VORBIS")
    return len(samples) / rate


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    work = [(key, text) for key, text in dialog() if not (OUT / (key + ".ogg")).exists()]
    with Pool(4, initializer=initialize, initargs=(Path(sys.argv[1]),)) as pool:
        seconds = 0
        for i, duration in enumerate(pool.imap_unordered(render, work), 1):
            seconds += duration
            if i % 10 == 0 or i == len(work):
                print(f"Rendered {i}/{len(work)} clips, {seconds:.0f}s of speech", flush=True)
