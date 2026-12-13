#!/usr/bin/env python3
"""Phase 2 broad sweep: Latency vs Coherence across context framing, token caps,
sampling presets, and Base/Instruct mixing strategies.
"""
import argparse
import json
import os
import re
import signal
import subprocess
import time
import urllib.request
from difflib import SequenceMatcher
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASE_MODEL = os.environ.get("BASE_MODEL", "thinkingmachines/Inkling-2-Mini-Base")
INSTRUCT_MODEL = os.environ.get("INSTRUCT_MODEL", "thinkingmachines/Inkling-2-Mini")

DM_NOTES = (
    "Gritty classic dark-fantasy tabletop campaign in rain-soaked Lantern Reach. "
    "Write 2-3 vivid, earthy sentences (iron, wet stone, tallow smoke, salt). "
    "Stay strictly faithful to the Table ruling and who is actually in this room. "
    "Never print raw numbers like HP, AC, or DC in narration."
)

ONE_SHOT = """Example:
Player: I pry up the loose floorboard beside the hearth.
Table: Investigation · d20 (15) + 2 vs DC 12 · Success.
DM: The warped oak plank gives with a dry crack, kicking up a puff of peat-dust and ash. Tucked between the joists lies a wax-wrapped bundle smelling faintly of tar and bitter herbs."""

TWO_SHOT = ONE_SHOT + """

Player: I swing my halberd at the warg's flank.
Table: Rowan hits Barrow warg for 9 damage (d20 (16) + 5 vs AC 12 · Flanking).
DM: Your blade bites deep behind the beast's shoulder as it lunges at your companion. Dark blood spatters the wet flagstones and the warg snarls, skidding back on hooked claws."""

TURNS = [
    {
        "turn": 1,
        "room": "taproom",
        "label": "Tavern Scan (Success)",
        "place": "The Drowned Lantern — Taproom",
        "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
        "npc": "Maren (tavern keeper behind the oak bar)",
        "standing_at": "Hearthstones",
        "hp": "12/12 HP",
        "pack": "longsword, torch, hemp rope",
        "combat": "",
        "action": "I scan the taproom for anyone watching the door.",
        "table": "Perception · d20 (16) + 2 vs DC 12 · Success.",
        "stakes": "check",
    },
    {
        "turn": 2,
        "room": "taproom",
        "label": "Question Barkeep (Success)",
        "place": "The Drowned Lantern — Taproom",
        "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
        "npc": "Maren (tavern keeper behind the oak bar)",
        "standing_at": "Oak bar",
        "hp": "12/12 HP",
        "pack": "longsword, torch, hemp rope",
        "combat": "",
        "action": "I lean over the bar and ask Maren who pulled the last body out of the well.",
        "table": "Persuasion · d20 (14) + 1 vs DC 13 · Success.",
        "stakes": "check",
    },
    {
        "turn": 3,
        "room": "courtyard",
        "label": "Enter Courtyard & Inspect Well",
        "place": "Rain-Slick Courtyard",
        "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
        "npc": "Nobody else is here",
        "standing_at": "Stone well",
        "hp": "12/12 HP",
        "pack": "longsword, torch, hemp rope",
        "combat": "",
        "action": "I step outside into the courtyard and peer over the stone well.",
        "table": "No mechanical change.",
        "stakes": "low",
    },
    {
        "turn": 4,
        "room": "courtyard",
        "label": "Jump Down Well (Fail + 4 HP Mishap)",
        "place": "Rain-Slick Courtyard",
        "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
        "npc": "Nobody else is here",
        "standing_at": "Stone well",
        "hp": "8/12 HP",
        "pack": "longsword, torch, hemp rope",
        "combat": "",
        "action": "I jump down the well.",
        "table": "Acrobatics · d20 (6) + 1 vs DC 12 · Failure. Mishap costs 4 HP (8/12 HP).",
        "stakes": "high",
    },
    {
        "turn": 5,
        "room": "courtyard",
        "label": "Sword Strike (Hit + Bloodied)",
        "place": "Rain-Slick Courtyard",
        "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
        "npc": "Hostile: Drowned Watchman",
        "standing_at": "Stone well",
        "hp": "8/12 HP",
        "pack": "longsword, torch, hemp rope",
        "combat": "Combat: Drowned Watchman (6/14 HP, Bloodied, rusted gaff).",
        "action": "I haul myself back over the lip and swing my longsword at the drowned watchman lunging from the fog.",
        "table": "Rowan hits Drowned Watchman for 8 damage (d20 (17) + 5 vs AC 13 · Bloodied).",
        "stakes": "high",
    },
    {
        "turn": 6,
        "room": "courtyard",
        "label": "Kick Into Well (Nat 1 Fumble + 3 HP)",
        "place": "Rain-Slick Courtyard",
        "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
        "npc": "Hostile: Drowned Watchman",
        "standing_at": "Stone well",
        "hp": "5/12 HP",
        "pack": "longsword, torch, hemp rope",
        "combat": "Combat: Drowned Watchman (6/14 HP, Bloodied, rusted gaff).",
        "action": "I try to kick the watchman backward into the well.",
        "table": "Athletics · d20 (1) + 3 vs DC 14 · Critical Failure (Natural 1)! Mishap costs 3 HP (5/12 HP).",
        "stakes": "high",
    },
    {
        "turn": 7,
        "room": "courtyard",
        "label": "Finishing Blow (Slain)",
        "place": "Rain-Slick Courtyard",
        "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
        "npc": "Slain: Drowned Watchman",
        "standing_at": "Stone well",
        "hp": "5/12 HP",
        "pack": "longsword, torch, hemp rope",
        "combat": "Combat ends: Drowned Watchman is slain.",
        "action": "I drive my longsword through the watchman's chest.",
        "table": "Rowan hits Drowned Watchman for 7 damage (d20 (15) + 5 vs AC 13 · Slain).",
        "stakes": "high",
    },
    {
        "turn": 8,
        "room": "taproom",
        "label": "Return to Taproom (No Check)",
        "place": "The Drowned Lantern — Taproom",
        "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
        "npc": "Maren (tavern keeper behind the oak bar)",
        "standing_at": "Oak bar",
        "hp": "5/12 HP",
        "pack": "longsword, torch, hemp rope",
        "combat": "",
        "action": "I kick the taproom door open, bleeding and soaked, and tell Maren a drowned watchman just crawled out of her well.",
        "table": "No mechanical change.",
        "stakes": "low",
    },
]

SAMPLING_PRESETS = {
    "balanced": {
        "temperature": 0.72,
        "min_p": 0.06,
        "top_p": 0.92,
        "repetition_penalty": 1.12,
        "repetition_context_size": 128,
        "presence_penalty": 0.15,
        "max_tokens": 96,
    },
    "tight": {
        "temperature": 0.58,
        "min_p": 0.08,
        "top_p": 0.88,
        "repetition_penalty": 1.15,
        "repetition_context_size": 160,
        "presence_penalty": 0.15,
        "max_tokens": 96,
    },
    "crisp": {
        "temperature": 0.75,
        "min_p": 0.08,
        "top_p": 0.90,
        "repetition_penalty": 1.18,
        "repetition_context_size": 160,
        "presence_penalty": 0.25,
        "max_tokens": 96,
    },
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


def trim_sentences(text: str, max_sents: int = 3) -> str:
    """Keep up to max_sents complete sentences, dropping trailing truncated fragments."""
    cleaned = re.sub(r"\s+", " ", text).strip()
    if not cleaned:
        return ""
    # Split on sentence-ending punctuation followed by space or end
    parts = re.findall(r'[^.!?]+[.!?]["\']?', cleaned)
    if parts:
        return " ".join(p.strip() for p in parts[:max_sents]).strip()
    return cleaned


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
    return trim_sentences(" ".join(kept).strip(), 3)


def call_base(base_url: str, prompt: str, preset: str, overrides: dict | None = None) -> str:
    body = {
        "model": BASE_MODEL,
        "prompt": prompt,
        "stop": ["\nPlayer", "\nDM:", "\n\n", "\nGM:", "\nTable:"],
        **SAMPLING_PRESETS[preset],
    }
    if overrides:
        body.update(overrides)
    res = post_json(f"{base_url}/completions", body)
    return clean_prose(res["choices"][0]["text"])


def call_instruct(base_url: str, prompt: str, max_tokens: int = 16, temp: float = 0.0) -> str:
    body = {
        "model": INSTRUCT_MODEL,
        "messages": [{"role": "user", "content": prompt}],
        "temperature": temp,
        "max_tokens": max_tokens,
    }
    res = post_json(f"{base_url}/chat/completions", body)
    return res["choices"][0]["message"]["content"].strip()


def words(text: str) -> list[str]:
    return re.findall(r"[a-z0-9']+", text.lower())


def ngrams(w: list[str], n: int = 6) -> set[tuple[str, ...]]:
    return {tuple(w[i : i + n]) for i in range(max(0, len(w) - n + 1))}


def has_repetition(prose: str, history: list[dict]) -> str:
    """Return reason string if prose repeats an earlier turn, shares a 6-gram, or locks opener."""
    w = words(prose)
    if len(w) < 4:
        return "too_short"
    norm = prose.strip().lower()
    ng = ngrams(w, 6)
    if history:
        prev_w = words(history[-1]["dm"])
        if len(prev_w) >= 2 and w[:2] == prev_w[:2]:
            return "opener_lock"
    for h in history[-6:]:
        prev = h["dm"].strip().lower()
        if norm == prev or SequenceMatcher(None, norm, prev).ratio() > 0.75:
            return "verbatim"
        if ng and (ng & ngrams(words(h["dm"]), 6)):
            return "ngram_copy"
    return ""


def build_scene_boundary_prompt(
    turn: dict, history: list[dict], shots: str = "one", extra_cue: str = ""
) -> str:
    """Only include raw transcript lines from the CURRENT room; compress earlier rooms into a 1-line recap."""
    earlier_notes = []
    same_room_lines = []
    for h in history:
        if h["room"] != turn["room"]:
            earlier_notes.append(f"{h['label']} ({h['place'].split('—')[0].strip()})")
        else:
            same_room_lines.append(f"Player: {h['action']}\nTable: {h['table']}\nDM: {h['dm']}")

    # Keep only last 4 turns in current room to keep prefill fast and prevent template drift
    same_room = "\n".join(same_room_lines[-4:])
    recap = ""
    if earlier_notes:
        recap = "Earlier: " + "; ".join(earlier_notes[-4:]) + ".\n"

    combat_line = f"\n{turn['combat']}" if turn["combat"] else ""
    facts = (
        f"Place: {turn['place']}. {turn['desc']}\n"
        f"Present here: {turn['npc']}.\n"
        f"Hero: Rowan, Fighter ({turn['hp']}, pack: {turn['pack']}).\n"
        f"Standing right at: {turn['standing_at']}."
        f"{combat_line}"
    )
    shot_block = ""
    if shots == "one":
        shot_block = "\n" + ONE_SHOT + "\n"
    elif shots == "two":
        shot_block = "\n" + TWO_SHOT + "\n"

    return (
        f"DM notes: {DM_NOTES}\n"
        f"{facts}\n"
        f"{recap}"
        f"{shot_block}\n"
        f"Current scene transcript:\n"
        f"{same_room + chr(10) if same_room else ''}"
        f"Player: {turn['action']}\n"
        f"Table: {turn['table']}\n"
        f"DM: {extra_cue}"
    )


def fast_judge(base_url: str, turn: dict, cands: list[str]) -> int:
    """Ultra-fast 4-token Instruct picker: returns 1-based index of best candidate."""
    numbered = "\n".join(f"{i+1}: {c}" for i, c in enumerate(cands))
    prompt = (
        f"Pick the single best DM narration number (1-{len(cands)}) matching the Table ruling, "
        f"present characters ({turn['npc']}), and gritty tone. Reply with ONLY the digit.\n"
        f"Action: {turn['action']}\nTable: {turn['table']}\n{numbered}\nBest:"
    )
    ans = call_instruct(base_url, prompt, max_tokens=4, temp=0.0)
    m = re.search(r"[1-3]", ans)
    if m:
        idx = int(m.group(0))
        if 1 <= idx <= len(cands):
            return idx
    return 1


def run_strategy(name: str, base_url: str) -> dict:
    history: list[dict] = []
    results = []
    t0_all = time.perf_counter()

    for turn in TURNS:
        t0 = time.perf_counter()
        notes = ""

        if name == "S1_scene_base_tight":
            prompt = build_scene_boundary_prompt(turn, history, shots="two")
            dm = call_base(base_url, prompt, "tight")
            rep_reason = has_repetition(dm, history)
            if rep_reason:
                notes = f"retry({rep_reason})"
                dm = call_base(base_url, prompt, "crisp", {"temperature": 0.80})

        elif name == "S2_scene_base_1shot":
            prompt = build_scene_boundary_prompt(turn, history, shots="one")
            dm = call_base(base_url, prompt, "balanced")
            rep_reason = has_repetition(dm, history)
            if rep_reason:
                notes = f"retry({rep_reason})"
                dm = call_base(base_url, prompt, "crisp", {"temperature": 0.80})

        elif name == "S3_scene_base_0shot":
            prompt = build_scene_boundary_prompt(turn, history, shots="none")
            dm = call_base(base_url, prompt, "crisp")
            rep_reason = has_repetition(dm, history)
            if rep_reason:
                notes = f"retry({rep_reason})"
                dm = call_base(base_url, prompt, "tight", {"temperature": 0.68})

        elif name == "S4_adaptive_best2":
            prompt = build_scene_boundary_prompt(turn, history, shots="one")
            if turn["stakes"] == "low":
                dm = call_base(base_url, prompt, "tight")
                notes = "fast_1x"
            else:
                c1 = call_base(base_url, prompt, "tight")
                c2 = call_base(base_url, prompt, "crisp")
                pick = fast_judge(base_url, turn, [c1, c2])
                dm = [c1, c2][pick - 1]
                notes = f"best2_pick={pick}"

        elif name == "S5_always_best2_fast":
            prompt = build_scene_boundary_prompt(turn, history, shots="one")
            c1 = call_base(base_url, prompt, "tight")
            c2 = call_base(base_url, prompt, "crisp")
            pick = fast_judge(base_url, turn, [c1, c2])
            dm = [c1, c2][pick - 1]
            notes = f"pick={pick}"

        elif name == "S6_scene_guardrail_fast":
            prompt = build_scene_boundary_prompt(turn, history, shots="one")
            dm = call_base(base_url, prompt, "tight")
            rev_prompt = (
                "Check if Draft DM contradicts the Table ruling or mentions characters not present "
                f"({turn['npc']}). If faithful, reply ONLY: OK\n"
                "If it contradicts, reply with a 2-sentence gritty rewrite (NEVER mention HP/DC/AC numbers).\n"
                f"Action: {turn['action']}\nTable: {turn['table']}\nDraft DM: {dm}"
            )
            rev = call_instruct(base_url, rev_prompt, max_tokens=110, temp=0.1)
            if rev.upper().startswith("OK"):
                notes = "guard_ok"
            else:
                notes = "guard_revised"
                dm = clean_prose(rev)

        elif name == "S7_best3_fast_judge":
            prompt = build_scene_boundary_prompt(turn, history, shots="one")
            c1 = call_base(base_url, prompt, "tight")
            c2 = call_base(base_url, prompt, "balanced")
            c3 = call_base(base_url, prompt, "crisp")
            pick = fast_judge(base_url, turn, [c1, c2, c3])
            dm = [c1, c2, c3][pick - 1]
            notes = f"pick={pick}"

        else:
            raise ValueError(name)

        dt = time.perf_counter() - t0
        rep_flag = has_repetition(dm, history)
        ghost = turn["room"] == "courtyard" and ("maren" in dm.lower())
        mech_leak = bool(re.search(r"\b(\d+/\d+\s*hp|\d+\s*hp|dc\s*\d+|ac\s*\d+|d20)\b", dm, re.I))
        wc = len(words(dm))
        ramble = wc > 70 or (dm and dm[-1] not in ".!?\"'")

        entry = {
            "turn": turn["turn"],
            "room": turn["room"],
            "place": turn["place"],
            "label": turn["label"],
            "action": turn["action"],
            "table": turn["table"],
            "dm": dm,
            "sec": round(dt, 2),
            "rep": rep_flag,
            "ghost": ghost,
            "mech_leak": mech_leak,
            "ramble": ramble,
            "wc": wc,
            "notes": notes,
        }
        history.append(entry)
        results.append(entry)
        flags = " ".join(
            f for f, cond in [
                (f"REP:{rep_flag}", bool(rep_flag)),
                ("GHOST", ghost),
                ("LEAK", mech_leak),
                ("RAMBLE", ramble),
            ] if cond
        )
        print(f"  [{name}] T{turn['turn']} ({dt:.1f}s) {f'[{flags}] ' if flags else ''}{dm}", flush=True)

    total = round(time.perf_counter() - t0_all, 2)
    return {
        "strategy": name,
        "total_sec": total,
        "avg_sec": round(total / len(results), 2),
        "ghosts": sum(1 for r in results if r["ghost"]),
        "reps": sum(1 for r in results if r["rep"]),
        "leaks": sum(1 for r in results if r["mech_leak"]),
        "rambles": sum(1 for r in results if r["ramble"]),
        "avg_words": round(sum(r["wc"] for r in results) / len(results), 1),
        "turns": results,
    }


def write_report(runs: list[dict], out_path: Path) -> None:
    lines = ["# Phase 2 Broad Sweep: Latency vs Coherence\n"]
    lines.append(f"- **Base:** `{BASE_MODEL}` (capped at `96` tokens + sentence trim)\n- **Instruct:** `{INSTRUCT_MODEL}`\n")
    lines.append("| Strategy | Avg/Turn (s) | Ghosts | Reps | Mech Leaks | Rambles | Avg Words |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|")
    for r in runs:
        lines.append(
            f"| `{r['strategy']}` | **{r['avg_sec']}s** | {r['ghosts']} | {r['reps']} | {r['leaks']} | {r['rambles']} | {r['avg_words']} |"
        )
    lines.append("")
    for r in runs:
        lines.append(f"## `{r['strategy']}` (avg {r['avg_sec']}s/turn)\n")
        for t in r["turns"]:
            badges = []
            if t["ghost"]:
                badges.append("`GHOST`")
            if t["rep"]:
                badges.append(f"`REP:{t['rep']}`")
            if t["mech_leak"]:
                badges.append("`LEAK`")
            if t["ramble"]:
                badges.append("`RAMBLE`")
            bstr = " " + " ".join(badges) if badges else ""
            lines.append(f"**T{t['turn']} · {t['label']}** ({t['sec']}s, {t['wc']}w){bstr}")
            lines.append(f"- *Table:* `{t['table']}`" + (f" · `{t['notes']}`" if t["notes"] else ""))
            lines.append(f"- **DM:** {t['dm']}\n")
    out_path.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8297)
    ap.add_argument("--out", default=str(ROOT / "tools" / "last_sweep_report.md"))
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

    strategies = [
        "S1_scene_base_tight",
        "S2_scene_base_1shot",
        "S3_scene_base_0shot",
        "S4_adaptive_best2",
        "S5_always_best2_fast",
        "S6_scene_guardrail_fast",
        "S7_best3_fast_judge",
    ]
    try:
        runs = []
        for s in strategies:
            print(f"\n=== Running {s} ===", flush=True)
            runs.append(run_strategy(s, base_url))
        out_path = Path(args.out)
        write_report(runs, out_path)
        print(f"\nSaved sweep report to {out_path}", flush=True)
    finally:
        if proc is not None:
            proc.send_signal(signal.SIGTERM)
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()


if __name__ == "__main__":
    main()
