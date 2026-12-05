#!/usr/bin/env python3
"""Author the original Artois mono SFX bank from resonances and filtered noise.

Python standard library only; no samples, recordings, soundfonts, or music.
The three engines use cyclic filter state and integer-cycle oscillators, so
their loop points retain both continuous texture and constant energy.

The repository's Godot .wav.import files pin uncompressed PCM (compress/mode=0)
for fresh clones. Rebuilds preserve existing import metadata, UIDs, and cache
paths while enforcing that setting; this script never invents import metadata.
"""

from __future__ import annotations

import argparse
from array import array
import hashlib
import json
import math
from pathlib import Path
import random
import re
import struct
import wave

RATE = 44100
TAU = math.tau
SPECS = {
    "pulse_laser": (0.24, 0.78), "autocannon": (0.27, 0.82),
    "shield_block": (0.43, 0.76), "shield_hit": (0.50, 0.76),
    "shield_break": (0.98, 0.83), "armour_hit": (0.40, 0.78),
    "hull_hit": (0.57, 0.82), "destruction": (2.75, 0.86),
    "missile_launch": (0.93, 0.79), "missile_impact": (1.45, 0.85),
    "missile_lock_tick": (0.10, 0.66), "missile_lock": (0.48, 0.71),
    "incoming_missile": (0.74, 0.75), "energy_empty": (0.34, 0.69),
    "recovery": (1.13, 0.72), "cruise_spool": (1.70, 0.78),
    "cruise_engage": (1.02, 0.83), "cruise_cancel": (0.60, 0.74),
    "dodge": (0.49, 0.78), "low_hull": (0.85, 0.70),
    "engine_idle": (2.0, 0.54), "engine_thrust": (2.0, 0.65),
    "afterburner": (2.0, 0.74),
}
LOOPS = {"engine_idle", "engine_thrust", "afterburner"}


def lowpass(samples: list[float], cutoff: float, cyclic: bool = False) -> list[float]:
    coefficient = math.exp(-TAU * cutoff / RATE)
    complement = 1.0 - coefficient
    previous = 0.0
    if cyclic:
        # The final state is the initial state of the following period. The
        # residual coefficient**N is negligible for every authored cutoff.
        for sample in samples:
            previous = previous * coefficient + sample * complement
    result = []
    for sample in samples:
        previous = previous * coefficient + sample * complement
        result.append(previous)
    return result


def noise(count: int, rng: random.Random, low: float, high: float,
          cyclic: bool = False) -> list[float]:
    raw = [rng.uniform(-1.0, 1.0) for _ in range(count)]
    upper = lowpass(raw, high, cyclic)
    if low > 0:
        lower = lowpass(raw, low, cyclic)
        upper = [a - b for a, b in zip(upper, lower)]
    rms = math.sqrt(sum(value * value for value in upper) / count)
    return [value * (0.23 / max(rms, 1e-9)) for value in upper]


def envelope(time: float, duration: float, decay: float | None,
             attack: float = 0.0015, release: float = 0.025) -> float:
    if time <= 0.0 or time >= duration:
        return 0.0
    opening = min(1.0, time / max(attack, 1e-6))
    ending = min(1.0, (duration - time) / max(release, 1e-6))
    smooth_attack = 0.5 - 0.5 * math.cos(math.pi * opening)
    smooth_release = 0.5 - 0.5 * math.cos(math.pi * ending)
    return smooth_attack * smooth_release * (math.exp(-time / decay) if decay else 1.0)


def tone(out: list[float], frequency: float, gain: float, duration: float,
         decay: float | None = None, start: float = 0.0,
         end: float | None = None, attack: float = 0.0015,
         release: float = 0.025, fm: float = 0.0) -> None:
    begin = round(start * RATE)
    count = min(round(duration * RATE), len(out) - begin)
    final_frequency = frequency if end is None else end
    slope = math.log(final_frequency / frequency) / duration
    for index in range(count):
        time = index / RATE
        phase = TAU * frequency * time if abs(slope) < 1e-9 else TAU * frequency * math.expm1(slope * time) / slope
        sample = math.sin(phase + fm * math.sin(phase * 0.503))
        out[begin + index] += gain * sample * envelope(time, duration, decay, attack, release)


def hiss(out: list[float], rng: random.Random, gain: float, duration: float,
         low: float, high: float, decay: float | None = None,
         start: float = 0.0, attack: float = 0.0015,
         release: float = 0.04, flutter: float = 0.0) -> None:
    begin = round(start * RATE)
    count = min(round(duration * RATE), len(out) - begin)
    layer = noise(count, rng, low, high)
    for index, sample in enumerate(layer):
        time = index / RATE
        flutter_gain = 0.75 + 0.25 * math.sin(TAU * flutter * time) if flutter else 1.0
        out[begin + index] += gain * sample * flutter_gain * envelope(time, duration, decay, attack, release)


def metal(out: list[float], frequency: float, gain: float, duration: float,
          start: float = 0.0, decay: float = 0.15) -> None:
    # Inharmonic struck-metal modes, rather than a musical sine alert.
    for index, (ratio, level) in enumerate([(1.0, 1.0), (1.47, 0.56), (2.09, 0.37), (2.76, 0.21), (4.03, 0.10)]):
        tone(out, frequency * ratio, gain * level, duration,
             decay / (1.0 + index * 0.23), start, attack=0.001, release=0.025)


def thump(out: list[float], gain: float, duration: float, frequency: float,
          end: float, start: float = 0.0, decay: float = 0.12) -> None:
    tone(out, frequency, gain, duration, decay, start, end=end, attack=0.002, fm=0.15)
    tone(out, frequency * 2.01, gain * 0.23, duration * 0.75,
         decay * 0.65, start, end=end * 2.01, attack=0.002)


def event(name: str, rng: random.Random) -> list[float]:
    duration = SPECS[name][0]
    out = [0.0] * round(duration * RATE)
    if name == "pulse_laser":
        tone(out, 2050, 0.52, 0.14, 0.044, end=610, fm=0.65)
        thump(out, 0.30, 0.17, 150, 72, decay=0.045)
        hiss(out, rng, 0.62, 0.105, 1800, 9800, 0.021)
        metal(out, 820, 0.085, 0.21, decay=0.055)
    elif name == "autocannon":
        thump(out, 0.67, 0.21, 118, 46, decay=0.056)
        hiss(out, rng, 1.45, 0.06, 550, 11500, 0.011)
        metal(out, 240, 0.32, 0.24, decay=0.047)
        metal(out, 910, 0.15, 0.13, start=0.047, decay=0.022)
        hiss(out, rng, 0.42, 0.09, 1700, 7600, 0.018, start=0.049)
    elif name == "shield_block":
        metal(out, 647, 0.46, 0.41, decay=0.13)
        metal(out, 310, 0.19, 0.29, decay=0.075)
        hiss(out, rng, 0.85, 0.16, 1500, 8500, 0.026)
        thump(out, 0.32, 0.24, 185, 93, decay=0.063)
    elif name == "shield_hit":
        tone(out, 730, 0.39, 0.44, 0.14, end=290, fm=1.65)
        tone(out, 121, 0.21, 0.34, 0.13, end=92)
        for start, gain in [(0.0, 0.76), (0.052, 0.42), (0.137, 0.23)]:
            hiss(out, rng, gain, 0.095, 700, 6500, 0.026, start=start, flutter=78)
        metal(out, 1180, 0.12, 0.37, decay=0.085)
    elif name == "shield_break":
        thump(out, 0.45, 0.43, 173, 52, decay=0.11)
        tone(out, 1400, 0.25, 0.69, 0.17, end=180, fm=2.2)
        for index, start in enumerate([0.0, 0.027, 0.081, 0.154, 0.272, 0.409, 0.583]):
            hiss(out, rng, 0.92 / (1 + index * 0.24), 0.18, 1800, 11000, 0.032, start=start)
            metal(out, 1760 - index * 173, 0.10 / (1 + index * 0.2), 0.23, start=start, decay=0.055)
        hiss(out, rng, 0.32, 0.94, 650, 6700, 0.25, attack=0.017)
    elif name == "armour_hit":
        metal(out, 178, 0.57, 0.38, decay=0.085)
        metal(out, 911, 0.17, 0.22, decay=0.032)
        hiss(out, rng, 1.10, 0.07, 650, 9700, 0.015)
        hiss(out, rng, 0.61, 0.28, 80, 820, 0.066)
        thump(out, 0.40, 0.22, 126, 63, decay=0.069)
    elif name == "hull_hit":
        thump(out, 0.86, 0.48, 106, 40, decay=0.16)
        hiss(out, rng, 0.96, 0.51, 50, 1450, 0.15)
        hiss(out, rng, 0.77, 0.08, 1700, 9600, 0.015)
        metal(out, 209, 0.21, 0.43, decay=0.12)
        metal(out, 561, 0.12, 0.23, start=0.115, decay=0.055)
        hiss(out, rng, 0.34, 0.14, 1000, 4200, 0.035, start=0.219)
    elif name in {"destruction", "missile_impact"}:
        large = name == "destruction"
        thump(out, 1.05, 1.15 if large else 0.75, 89 if large else 121, 29 if large else 38, decay=0.31 if large else 0.18)
        hiss(out, rng, 1.55, 0.13, 600, 12000, 0.018)
        hiss(out, rng, 1.72, duration - 0.04, 25, 370, 0.66 if large else 0.34, attack=0.009, release=0.18)
        hiss(out, rng, 0.92, duration - 0.06, 150, 2350, 0.77 if large else 0.36, attack=0.018, release=0.2)
        hiss(out, rng, 0.43, duration - 0.07, 2300, 8700, 0.57 if large else 0.30, attack=0.027, release=0.2)
        for index, start in enumerate([0.075, 0.217, 0.473, 0.861] if large else [0.055, 0.157, 0.346]):
            metal(out, 281 + index * 137, 0.21 / (1 + index * 0.5), 0.48, start=start, decay=0.095)
            hiss(out, rng, 0.62 / (1 + index * 0.28), 0.24, 450, 5400, 0.051, start=start)
    elif name == "missile_launch":
        metal(out, 368, 0.27, 0.18, decay=0.031)
        hiss(out, rng, 0.99, 0.16, 1000, 10000, 0.022)
        thump(out, 0.46, 0.33, 147, 70, decay=0.12)
        hiss(out, rng, 1.07, 0.85, 190, 5900, 0.29, start=0.043, attack=0.04, release=0.13, flutter=34)
        tone(out, 486, 0.20, 0.74, 0.23, start=0.055, end=141, attack=0.035, fm=1.3)
    elif name == "missile_lock_tick":
        metal(out, 1482, 0.36, 0.084, decay=0.012)
        hiss(out, rng, 0.62, 0.035, 3200, 12000, 0.007)
        tone(out, 680, 0.13, 0.056, 0.012, end=590)
    elif name == "missile_lock":
        for index, frequency in enumerate([553, 830, 1107]):
            metal(out, frequency, 0.31, 0.24, start=index * 0.087, decay=0.049)
            hiss(out, rng, 0.24, 0.05, 2200, 7800, 0.009, start=index * 0.087)
        tone(out, 277, 0.12, 0.39, 0.13, start=0.043)
    elif name == "incoming_missile":
        for start, frequency in [(0.0, 293), (0.315, 391)]:
            for harmonic, gain in [(1, 0.31), (3, 0.10), (5, 0.045)]:
                tone(out, frequency * harmonic, gain, 0.26, None, start=start, attack=0.012, release=0.055, fm=0.22)
            hiss(out, rng, 0.30, 0.27, 460, 3100, None, start=start, attack=0.018, flutter=31)
        metal(out, 196, 0.11, 0.69, decay=0.20)
    elif name == "energy_empty":
        for start, frequency in [(0.0, 281), (0.108, 177)]:
            metal(out, frequency, 0.36, 0.19, start=start, decay=0.031)
            hiss(out, rng, 0.45, 0.052, 750, 5200, 0.010, start=start)
        tone(out, 139, 0.20, 0.29, 0.072, end=58, fm=0.9)
    elif name == "recovery":
        for index, frequency in enumerate([293.66, 440.0, 587.33, 873.0]):
            tone(out, frequency, 0.19 / (1 + index * 0.25), 1.03 - index * 0.06, 0.39, start=index * 0.022, attack=0.047, release=0.16)
        tone(out, 338, 0.095, 0.84, 0.35, end=674, attack=0.06, fm=0.5)
        hiss(out, rng, 0.19, 1.06, 1600, 6500, 0.30, attack=0.055, release=0.19)
    elif name == "cruise_spool":
        for harmonic, gain in [(1, 0.27), (2, 0.19), (3, 0.09), (5, 0.035)]:
            tone(out, 47 * harmonic, gain, 1.66, None, end=253 * harmonic, attack=0.35, release=0.055, fm=0.11)
        hiss(out, rng, 0.64, 1.65, 190, 4200, None, attack=0.65, release=0.08, flutter=22)
        metal(out, 169, 0.13, 0.44, decay=0.11)
    elif name == "cruise_engage":
        thump(out, 0.79, 0.73, 153, 37, decay=0.20)
        tone(out, 1190, 0.30, 0.54, 0.14, end=344, fm=0.8)
        hiss(out, rng, 1.08, 0.96, 150, 6200, 0.27, attack=0.009, release=0.14)
        metal(out, 167, 0.20, 0.55, decay=0.10)
    elif name == "cruise_cancel":
        tone(out, 431, 0.37, 0.49, 0.17, end=58, fm=1.5)
        hiss(out, rng, 0.72, 0.51, 200, 4300, 0.14, attack=0.007, flutter=43)
        metal(out, 226, 0.30, 0.22, start=0.323, decay=0.046)
        thump(out, 0.24, 0.24, 121, 65, start=0.30, decay=0.058)
    elif name == "dodge":
        hiss(out, rng, 1.14, 0.30, 850, 10500, 0.074, attack=0.006, release=0.08)
        hiss(out, rng, 0.49, 0.25, 180, 3500, 0.082, start=0.13, attack=0.012)
        tone(out, 940, 0.23, 0.31, 0.080, end=178, fm=1.8)
        thump(out, 0.44, 0.23, 122, 54, decay=0.062)
    elif name == "low_hull":
        metal(out, 110, 0.34, 0.80, decay=0.23)
        tone(out, 164.8, 0.15, 0.75, 0.27, attack=0.009)
        hiss(out, rng, 0.25, 0.20, 170, 1700, 0.047)
        metal(out, 330, 0.075, 0.34, start=0.24, decay=0.09)
    else:
        raise ValueError(name)
    return out


def engine(name: str, rng: random.Random) -> list[float]:
    count = round(SPECS[name][0] * RATE)
    out = [0.0] * count
    if name == "engine_idle":
        fundamental, roughness, jet, high = 40.0, 0.15, 0.045, 940.0
    elif name == "engine_thrust":
        fundamental, roughness, jet, high = 60.0, 0.20, 0.17, 2900.0
    else:
        fundamental, roughness, jet, high = 85.0, 0.24, 0.30, 7200.0
    rumble = noise(count, rng, 28.0, 460.0, cyclic=True)
    air = noise(count, rng, 170.0, high, cyclic=True)
    for index in range(count):
        time = index / RATE
        pulse = 0.88 + 0.08 * math.sin(TAU * 6.0 * time) + 0.04 * math.sin(TAU * 11.0 * time)
        # Every partial completes an integer number of cycles in two seconds.
        core = (0.31 * math.sin(TAU * fundamental * time)
                + 0.18 * math.sin(TAU * fundamental * 2 * time + 0.42)
                + 0.10 * math.sin(TAU * fundamental * 3 * time + 1.14)
                + 0.047 * math.sin(TAU * (fundamental * 5 + 0.5) * time + 2.3))
        metallic = 0.031 * math.sin(TAU * (fundamental * 3.5) * time + 0.55 * math.sin(TAU * 2 * time))
        out[index] = pulse * (core + metallic + roughness * rumble[index]) + jet * air[index]
    return out


def finish(samples: list[float], target_peak: float, loop: bool) -> array:
    dc = sum(samples) / len(samples)
    duration = len(samples) / RATE
    shaped = []
    for index, value in enumerate(samples):
        # Gentle analogue-style saturation binds the hand-layered transients.
        value = math.tanh((value - dc) * 1.12)
        if not loop:
            value *= envelope(index / RATE, duration, None, attack=0.0018,
                              release=min(0.08, duration * 0.18))
        shaped.append(value)
    # Removing the residual DC after saturation keeps engines centred without
    # a DC step at their circular loop boundary.
    if loop:
        dc = sum(shaped) / len(shaped)
        shaped = [value - dc for value in shaped]
    scale = target_peak / max(abs(value) for value in shaped)
    pcm = array("h", (round(max(-0.999, min(0.999, value * scale)) * 32767) for value in shaped))
    if not loop:
        pcm[0] = pcm[-1] = 0
    return pcm


def write_wav(path: Path, pcm: array) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes(b"".join(struct.pack("<h", sample) for sample in pcm))


def pin_existing_import(path: Path) -> None:
    """Retain Godot-authored metadata while keeping the bank as raw PCM."""
    metadata = path.with_name(path.name + ".import")
    if not metadata.is_file():
        return
    original = metadata.read_bytes().decode("utf-8")
    revised, count = re.subn(
        r"(?m)^([ \t]*compress/mode[ \t]*=[ \t]*)\d+([ \t]*)(?=\r?$)",
        lambda match: match.group(1) + "0" + match.group(2), original)
    if count == 0:
        newline = "\r\n" if "\r\n" in original else "\n"
        revised, sections = re.subn(
            r"(?m)^\[params\][ \t]*(?=\r?$)",
            lambda match: match.group(0) + newline + "compress/mode=0",
            original, count=1)
        if sections == 0:
            revised = original + ("" if original.endswith("\n") else newline)
            revised += newline + "[params]" + newline + "compress/mode=0" + newline
    if revised != original:
        metadata.write_bytes(revised.encode("utf-8"))


def metrics(pcm: array, loop: bool) -> dict:
    normal = [value / 32768.0 for value in pcm]
    rms = math.sqrt(sum(value * value for value in normal) / len(normal))
    step_rms = math.sqrt(sum((b - a) ** 2 for a, b in zip(normal, normal[1:])) / (len(normal) - 1))
    tail = normal[-round(RATE * 0.01):]
    tail_rms = math.sqrt(sum(value * value for value in tail) / len(tail))
    return {"duration_seconds": len(pcm) / RATE, "rms": rms,
            "peak": max(abs(value) for value in normal),
            "dc": sum(normal) / len(normal), "loop": loop,
            "boundary_jump": abs(normal[-1] - normal[0]),
            "boundary_vs_step_rms": abs(normal[-1] - normal[0]) / max(step_rms, 1e-9),
            "tail_10ms_vs_rms": tail_rms / rms,
            "sha256_pcm": hashlib.sha256(pcm.tobytes()).hexdigest()}


def audition(bank: dict[str, array], destination: Path) -> None:
    combined = array("h")
    for name, pcm in bank.items():
        combined.extend(array("h", [0]) * round(RATE * 0.25))
        combined.extend(pcm)
    combined.extend(array("h", [0]) * round(RATE * 0.5))
    write_wav(destination, combined)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    project = Path(__file__).resolve().parents[2]
    parser.add_argument("--output", type=Path, default=project / "assets/audio/artois")
    parser.add_argument("--audition", type=Path)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    bank = {}
    report = {}
    for index, (name, (_, peak)) in enumerate(SPECS.items()):
        rng = random.Random(1415 + index * 8191)
        pcm = finish(engine(name, rng) if name in LOOPS else event(name, rng), peak, name in LOOPS)
        destination = args.output / (name + ".wav")
        write_wav(destination, pcm)
        pin_existing_import(destination)
        bank[name] = pcm
        report[name] = metrics(pcm, name in LOOPS)
        print(f"{name:20} {len(pcm) / RATE:4.2f}s  rms={report[name]['rms']:.3f}  peak={report[name]['peak']:.3f}")
    total = sum((args.output / (name + ".wav")).stat().st_size for name in bank)
    assert 1_000_000 <= total <= 3_000_000, f"Bank budget exceeded: {total} bytes"
    assert len({entry["sha256_pcm"] for entry in report.values()}) == len(report)
    for name, entry in report.items():
        assert entry["rms"] > 0.004 and entry["peak"] < 0.9 and abs(entry["dc"]) < 0.025, (name, entry)
        if entry["loop"]:
            assert entry["boundary_vs_step_rms"] < 3.0, (name, entry)
        else:
            assert entry["boundary_jump"] == 0 and entry["tail_10ms_vs_rms"] < 0.1, (name, entry)
    summary = {"sample_rate": RATE, "channels": 1, "sample_width_bits": 16,
               "files": len(bank), "total_bytes": total, "clips": report}
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(json.dumps(summary, indent=2) + "\n")
    if args.audition:
        audition(bank, args.audition)
    print(f"Validated {len(bank)} clips, {total:,} bytes; original procedural synthesis only.")


if __name__ == "__main__":
    main()
