#!/usr/bin/env python3
"""Live multi-turn simulation benchmark comparing context levels and Base/Instruct mixing strategies.

Runs against the local MLX server (inference/serve.py), spinning up a temporary
instance automatically if no server is already listening on --port.
"""
import argparse
import json
import os
import re
import signal
import subprocess
import sys
import time
import urllib.error
import urllib.request
from difflib import SequenceMatcher
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASE_MODEL = os.environ.get("BASE_MODEL", "thinkingmachines/Inkling-2-Mini-Base")
INSTRUCT_MODEL = os.environ.get("INSTRUCT_MODEL", "thinkingmachines/Inkling-2-Mini")

DM_NOTES = (
    "Gritty classic dark-fantasy tabletop campaign in the rain-soaked harbor of Lantern Reach. "
    "Use earthy, sensory, 2-3 sentence prose (iron, damp stone, tallow smoke, salt). "
    "Never invent items, damage, or outcomes beyond the Table ruling. "
    "Keep stakes physical and immediate."
)

FEW_SHOT = """Example exchanges (match this grounded, earthy, 2-3 sentence tabletop DM voice):
Player: I pry up the loose floorboard beside the hearth.
Table: Investigation · d20 (15) + 2 vs DC 12 · Success.
DM: The warped oak plank gives with a dry crack, kicking up a puff of peat-dust and ash. Tucked between the joists lies a wax-wrapped bundle smelling faintly of tar and bitter herbs.

Player: I swing my halberd at the warg's flank.
Table: Rowan hits Barrow warg for 9 damage (d20 (16) + 5 vs AC 12 · Flanking).
DM: Your blade bites deep behind the beast's shoulder as it lunges at your companion. Dark blood spatters the wet flagstones and the warg snarls, skidding back on hooked claws."""

TURNS = [
    {
        "turn": 1,
        "label": "Tavern Scan (Success)",
        "place": "The Drowned Lantern — Taproom",
        "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
        "npc": "Maren (tavern keeper, wiping pewter mugs behind the oak bar)",
        "standing_at": "Hearthstones",
        "hp": "12/12 HP",
        "pack": "longsword, torch, 50ft hemp rope, healing draught",
        "combat": "",
        "action": "I scan the taproom for anyone watching the door.",
        "table": "Perception · d20 (16) + 2 vs DC 12 · Success.",
    },
    {
        "turn": 2,
        "label": "Question Barkeep (Success)",
        "place": "The Drowned Lantern — Taproom",
        "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
        "npc": "Maren (tavern keeper, wiping pewter mugs behind the oak bar)",
        "standing_at": "Oak bar",
        "hp": "12/12 HP",
        "pack": "longsword, torch, 50ft hemp rope, healing draught",
        "combat": "",
        "action": "I lean over the bar and ask Maren who pulled the last body out of the well.",
        "table": "Persuasion · d20 (14) + 1 vs DC 13 · Success.",
    },
    {
        "turn": 3,
        "label": "Inspect Well (No Check)",
        "place": "Rain-Slick Courtyard",
        "desc": "A walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
        "npc": "None",
        "standing_at": "Stone well",
        "hp": "12/12 HP",
        "pack": "longsword, torch, 50ft hemp rope, healing draught",
        "combat": "",
        "action": "I walk out to the courtyard and peer over the stone well.",
        "table": "No mechanical change.",
    },
    {
        "turn": 4,
        "label": "Jump Down Well (Fail + 4 HP Mishap)",
        "place": "Rain-Slick Courtyard",
        "desc": "A walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
        "npc": "None",
        "standing_at": "Stone well",
        "hp": "8/12 HP",
        "pack": "longsword, torch, 50ft hemp rope, healing draught",
        "combat": "",
        "action": "I jump down the well.",
        "table": "Acrobatics · d20 (6) + 1 vs DC 12 · Failure. Mishap costs 4 HP (8/12 HP).",
    },
    {
        "turn": 5,
        "label": "Sword Strike (Hit + Bloodied)",
        "place": "Rain-Slick Courtyard",
        "desc": "A walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
        "npc": "None",
        "standing_at": "Stone well",
        "hp": "8/12 HP",
        "pack": "longsword, torch, 50ft hemp rope, healing draught",
        "combat": "Active combat: Drowned Watchman (6/14 HP, Bloodied, armed with rusted gaff).",
        "action": "I haul myself back over the lip and swing my longsword at the drowned watchman lunging from the fog.",
        "table": "Rowan hits Drowned Watchman for 8 damage (d20 (17) + 5 vs AC 13 · Bloodied).",
    },
    {
        "turn": 6,
        "label": "Kick Into Well (Nat 1 Fumble + 3 HP)",
        "place": "Rain-Slick Courtyard",
        "desc": "A walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
        "npc": "None",
        "standing_at": "Stone well",
        "hp": "5/12 HP",
        "pack": "longsword, torch, 50ft hemp rope, healing draught",
        "combat": "Active combat: Drowned Watchman (6/14 HP, Bloodied, armed with rusted gaff).",
        "action": "I try to kick the watchman backward into the well.",
        "table": "Athletics · d20 (1) + 3 vs DC 14 · Critical Failure (Natural 1)! Mishap costs 3 HP (5/12 HP).",
    },
]

BASE_SAMPLING = {
    "temperature": 0.72,
    "min_p": 0.06,
    "top_p": 0.92,
    "repetition_penalty": 1.12,
    "repetition_context_size": 128,
    "presence_penalty": 0.15,
    "max_tokens": 140,
}


def post_json(url: str, payload: dict) -> dict:
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        url, data=data, headers={"Content-Type": "application/json"}, method="POST"
    )
    with urllib.request.urlopen(req, timeout=300) as resp:
        return json.loads(resp.read().decode("utf-8"))


def check_health(base_url: str) -> bool:
    try:
        with urllib.request.urlopen(f"{base_url}/health", timeout=2) as resp:
            return resp.status in (200, 204)
    except Exception:
        return False


def call_base(base_url: str, prompt: str, overrides: dict | None = None) -> str:
    body = {
        "model": BASE_MODEL,
        "prompt": prompt,
        "stop": ["\nPlayer", "\nDM:", "\n\n", "\nGM:", "\nTable:"],
        **BASE_SAMPLING,
    }
    if overrides:
        body.update(overrides)
    res = post_json(f"{base_url}/completions", body)
    return clean_prose(res["choices"][0]["text"])


def call_instruct(base_url: str, prompt: str, max_tokens: int = 220, temp: float = 0.10) -> str:
    body = {
        "model": INSTRUCT_MODEL,
        "messages": [{"role": "user", "content": prompt}],
        "temperature": temp,
        "max_tokens": max_tokens,
    }
    res = post_json(f"{base_url}/chat/completions", body)
    return res["choices"][0]["message"]["content"].strip()


def clean_prose(raw: str) -> str:
    kept = []
    for chunk in raw.split("\n"):
        line = chunk.strip()
        if not line:
            if kept:
                break
            continue
        head = line.split(":", 1)[0].strip().lower()
        if ":" in line and head in ("player", "table", "dm", "gm", "system"):
            break
        kept.append(line)
        if len(kept) >= 2:
            break
    return " ".join(kept).strip()


def format_history(history: list[dict], limit: int = 6) -> str:
    lines = []
    for h in history[-limit:]:
        lines.append(f"Player: {h['action']}")
        lines.append(f"Table: {h['table']}")
        lines.append(f"DM: {h['dm']}")
    return "\n".join(lines)


def build_minimal_prompt(turn: dict, history: list[dict]) -> str:
    hist = format_history(history)
    return (
        f"DM notes: {DM_NOTES}\n"
        f"Location: {turn['place']}. {turn['desc']}\n\n"
        f"{hist + chr(10) if hist else ''}"
        f"Player: {turn['action']}\n"
        f"Table: {turn['table']}\n"
        f"DM: "
    )


def build_live_prompt(turn: dict, history: list[dict], extra_cue: str = "") -> str:
    hist = format_history(history)
    combat_line = f"\n{turn['combat']}" if turn["combat"] else ""
    facts = (
        f"Place: {turn['place']}. {turn['desc']}\n"
        f"Present here: {turn['npc']}.\n"
        f"Company: Rowan, Fighter ({turn['hp']}, pack: {turn['pack']}).\n"
        f"Standing right at: {turn['standing_at']}."
        f"{combat_line}"
    )
    return (
        f"DM notes: {DM_NOTES}\n"
        f"{facts}\n"
        f"{FEW_SHOT}\n\n"
        f"Session transcript:\n"
        f"{hist + chr(10) if hist else ''}"
        f"Player: {turn['action']}\n"
        f"Table: {turn['table']}\n"
        f"DM: {extra_cue}"
    )


def is_repeat(prose: str, history: list[dict]) -> bool:
    norm = prose.strip().lower()
    if not norm:
        return True
    for h in history[-6:]:
        prev = h["dm"].strip().lower()
        if norm == prev or SequenceMatcher(None, norm, prev).ratio() > 0.78:
            return True
    return False


def run_strategy(name: str, base_url: str) -> dict:
    history: list[dict] = []
    results = []
    t0_all = time.perf_counter()

    for turn in TURNS:
        t0 = time.perf_counter()
        notes = ""

        if name == "1_minimal_base":
            # Pre-fix baseline: static context, default temperature, no repeat penalty, no guardrail
            prompt = build_minimal_prompt(turn, history)
            dm = call_base(
                base_url,
                prompt,
                overrides={"repetition_penalty": 1.0, "presence_penalty": 0.0, "min_p": 0.0, "top_p": 0.0},
            )

        elif name == "2_live_base":
            # Live state context + sampling coherence + anti-repeat retry, no Instruct review
            prompt = build_live_prompt(turn, history)
            dm = call_base(base_url, prompt)
            if is_repeat(dm, history):
                notes = "retry(repeat)"
                dm = "In response, " + call_base(base_url, build_live_prompt(turn, history, "In response, "))

        elif name == "3_live_guardrail":
            # Current production default: Live state + Base + Instruct guardrail review
            prompt = build_live_prompt(turn, history)
            dm = call_base(base_url, prompt)
            if is_repeat(dm, history):
                dm = "In response, " + call_base(base_url, build_live_prompt(turn, history, "In response, "))
            review_prompt = (
                "Review this tabletop DM narration against the authoritative facts and Table ruling.\n"
                "Rules: Keep the Base DM's gritty voice and sensory details intact whenever possible. "
                "ONLY revise if it contradicts the Table ruling (e.g., turns a failure/mishap into a success, "
                "ignores HP damage, or invents loot/death).\n"
                'Return ONLY JSON: {"ok": true} or {"ok": false, "text": "2-3 sentence corrected narration"}.\n'
                f"Place: {turn['place']} | Hero: {turn['hp']} | Standing at: {turn['standing_at']}\n"
                f"Action: {turn['action']}\nTable: {turn['table']}\nDraft DM: {dm}"
            )
            raw_rev = call_instruct(base_url, review_prompt, max_tokens=200)
            try:
                rev = json.loads(raw_rev.strip().removeprefix("```json").removesuffix("```").strip())
                if isinstance(rev, dict) and rev.get("ok") is False and rev.get("text"):
                    notes = "guardrail_revised"
                    dm = clean_prose(str(rev["text"]))
                else:
                    notes = "guardrail_ok"
            except Exception:
                notes = "guardrail_parse_err"

        elif name == "4_instruct_beat_to_base":
            # Instruct first distills a concrete 1-sentence physical beat, then Base writes the raw prose
            beat_prompt = (
                "You are a tabletop mechanics director preparing a 1-sentence factual beat for the narrator.\n"
                "Describe ONLY the concrete physical outcome dictated by the Table ruling and current state. "
                "No flowery prose, max 25 words.\n"
                f"Place: {turn['place']} | Standing at: {turn['standing_at']} | Hero: {turn['hp']}\n"
                f"{turn['combat']}\n"
                f"Player: {turn['action']}\nTable: {turn['table']}\nBeat:"
            )
            beat = call_instruct(base_url, beat_prompt, max_tokens=60, temp=0.15)
            notes = f"beat: {beat}"
            prompt = build_live_prompt(turn, history)
            # Inject the factual beat right before DM:
            prompt = prompt.rsplit("DM: ", 1)[0] + f"Outcome beat: {beat}\nDM: "
            dm = call_base(base_url, prompt)
            if is_repeat(dm, history):
                dm = call_base(base_url, prompt + "In response, ")

        elif name == "5_loom_best_of_3":
            # Generate 3 Base candidates, Instruct selects the best grounded & vivid one
            prompt = build_live_prompt(turn, history)
            cands = []
            for i in range(3):
                c = call_base(base_url, prompt, overrides={"temperature": 0.72 + i * 0.08})
                cands.append(c)
            judge_prompt = (
                "Pick the single best tabletop DM narration (1, 2, or 3) that faithfully matches the Table ruling "
                "(including any failure, damage, or combat state), avoids repeating earlier lines, and reads like gritty fantasy.\n"
                f"Action: {turn['action']}\nTable: {turn['table']}\n"
                f"1: {cands[0]}\n2: {cands[1]}\n3: {cands[2]}\n"
                'Return ONLY JSON: {"pick": 1, "why": "short reason"}'
            )
            raw_j = call_instruct(base_url, judge_prompt, max_tokens=80)
            pick = 1
            why = ""
            try:
                j = json.loads(raw_j.strip().removeprefix("```json").removesuffix("```").strip())
                pick = max(1, min(3, int(j.get("pick", 1))))
                why = str(j.get("why", ""))
            except Exception:
                why = "parse_fallback"
            dm = cands[pick - 1]
            notes = f"pick={pick} ({why})"

        else:
            raise ValueError(name)

        dt = time.perf_counter() - t0
        rep = is_repeat(dm, history)
        entry = {
            "turn": turn["turn"],
            "label": turn["label"],
            "action": turn["action"],
            "table": turn["table"],
            "dm": dm,
            "sec": round(dt, 2),
            "repeat": rep,
            "notes": notes,
        }
        history.append(entry)
        results.append(entry)
        print(f"  [{name}] T{turn['turn']} ({dt:.1f}s) {'[REPEAT] ' if rep else ''}{dm}", flush=True)

    total = round(time.perf_counter() - t0_all, 2)
    repeats = sum(1 for r in results if r["repeat"])
    return {
        "strategy": name,
        "total_sec": total,
        "avg_sec": round(total / len(results), 2),
        "repeats": repeats,
        "turns": results,
    }


def write_report(runs: list[dict], out_path: Path) -> None:
    lines = ["# Live Multi-Turn Model Strategy Benchmark\n"]
    lines.append(f"- **Base:** `{BASE_MODEL}`\n- **Instruct:** `{INSTRUCT_MODEL}`\n")
    lines.append("| Strategy | Total (s) | Avg/Turn (s) | Repeats |")
    lines.append("|---|---:|---:|---:|")
    for r in runs:
        lines.append(f"| `{r['strategy']}` | {r['total_sec']} | {r['avg_sec']} | {r['repeats']} |")
    lines.append("")
    for r in runs:
        lines.append(f"## `{r['strategy']}` (avg {r['avg_sec']}s/turn, {r['repeats']} repeats)\n")
        for t in r["turns"]:
            lines.append(f"**T{t['turn']} · {t['label']}** ({t['sec']}s){' · `REPEAT`' if t['repeat'] else ''}")
            lines.append(f"- *Player:* {t['action']}")
            lines.append(f"- *Table:* `{t['table']}`")
            if t["notes"]:
                lines.append(f"- *Meta:* `{t['notes']}`")
            lines.append(f"- **DM:** {t['dm']}\n")
    out_path.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8296)
    ap.add_argument("--strategies", nargs="+", default=[
        "1_minimal_base",
        "2_live_base",
        "3_live_guardrail",
        "4_instruct_beat_to_base",
        "5_loom_best_of_3",
    ])
    ap.add_argument("--out", default=str(ROOT / "tools" / "last_sim_report.md"))
    args = ap.parse_args()

    base_url = f"http://127.0.0.1:{args.port}/v1"
    proc = None
    if not check_health(base_url):
        env = os.environ.copy()
        env["HF_HUB_OFFLINE"] = "1"
        print(f"Starting temporary MLX server on port {args.port}...", flush=True)
        proc = subprocess.Popen(
            [str(ROOT / ".venv/bin/python"), str(ROOT / "inference/serve.py"), "--slots", "2", "--port", str(args.port)],
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
        )
        for _ in range(90):
            if proc.poll() is not None:
                err = proc.stderr.read().decode("utf-8", errors="replace")
                raise RuntimeError(f"serve.py exited early:\n{err}")
            if check_health(base_url):
                break
            time.sleep(0.5)
        else:
            proc.terminate()
            raise RuntimeError("Timed out waiting for serve.py health check")

    try:
        runs = []
        for strat in args.strategies:
            print(f"\n=== Running {strat} ===", flush=True)
            runs.append(run_strategy(strat, base_url))
        out_path = Path(args.out)
        write_report(runs, out_path)
        print(f"\nSaved full report to {out_path}", flush=True)
    finally:
        if proc is not None:
            proc.send_signal(signal.SIGTERM)
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()


if __name__ == "__main__":
    main()
