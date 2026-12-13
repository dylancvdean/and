#!/usr/bin/env python3
"""20-turn long-horizon tabletop simulation testing gentle sampling, scene-boundary
context, and Adaptive Best-of-2 vs Fast Guardrail across 4 locations.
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

TURNS = [
    # --- Act I: Taproom ---
    {"turn": 1, "room": "taproom", "place": "The Drowned Lantern — Taproom",
     "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
     "npc": "Maren (tavern keeper behind the oak bar)", "standing_at": "Hearthstones",
     "hp": "12/12 HP", "pack": "longsword, torch, hemp rope", "combat": "", "stakes": "check",
     "label": "Tavern Scan (Success)",
     "action": "I scan the taproom for anyone watching the door.",
     "table": "Perception · d20 (16) + 2 vs DC 12 · Success."},
    {"turn": 2, "room": "taproom", "place": "The Drowned Lantern — Taproom",
     "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
     "npc": "Maren (tavern keeper behind the oak bar)", "standing_at": "Oak bar",
     "hp": "12/12 HP", "pack": "longsword, torch, hemp rope", "combat": "", "stakes": "check",
     "label": "Question Maren (Success)",
     "action": "I lean over the bar and ask Maren who pulled the last body out of the well.",
     "table": "Persuasion · d20 (14) + 1 vs DC 13 · Success."},
    {"turn": 3, "room": "taproom", "place": "The Drowned Lantern — Taproom",
     "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
     "npc": "Maren (tavern keeper behind the oak bar)", "standing_at": "Oak bar",
     "hp": "12/12 HP", "pack": "longsword, torch, hemp rope, iron key", "combat": "", "stakes": "low",
     "label": "Take Cellar Key",
     "action": "I pocket the rusted cellar key she slid across the counter and head for the back door.",
     "table": "Rowan takes iron key."},

    # --- Act II: Rain-Slick Courtyard ---
    {"turn": 4, "room": "courtyard", "place": "Rain-Slick Courtyard",
     "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
     "npc": "Nobody else is here", "standing_at": "Stone well",
     "hp": "12/12 HP", "pack": "longsword, torch, hemp rope, iron key", "combat": "", "stakes": "low",
     "label": "Inspect Well",
     "action": "I step outside into the courtyard and peer over the stone well.",
     "table": "No mechanical change."},
    {"turn": 5, "room": "courtyard", "place": "Rain-Slick Courtyard",
     "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
     "npc": "Nobody else is here", "standing_at": "Stone well",
     "hp": "8/12 HP", "pack": "longsword, torch, hemp rope, iron key", "combat": "", "stakes": "high",
     "label": "Jump Down Well (Fail + 4 HP Mishap)",
     "action": "I jump down the well.",
     "table": "Acrobatics · d20 (6) + 1 vs DC 12 · Failure. Mishap costs 4 HP (8/12 HP)."},
    {"turn": 6, "room": "courtyard", "place": "Rain-Slick Courtyard",
     "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
     "npc": "Hostile: Drowned Watchman", "standing_at": "Stone well",
     "hp": "8/12 HP", "pack": "longsword, torch, hemp rope, iron key",
     "combat": "Combat: Drowned Watchman (6/14 HP, Bloodied, rusted gaff).", "stakes": "high",
     "label": "Sword Strike (Hit + Bloodied)",
     "action": "I haul myself back over the lip and swing my longsword at the drowned watchman lunging from the fog.",
     "table": "Rowan hits Drowned Watchman for 8 damage (d20 (17) + 5 vs AC 13 · Bloodied)."},
    {"turn": 7, "room": "courtyard", "place": "Rain-Slick Courtyard",
     "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
     "npc": "Hostile: Drowned Watchman", "standing_at": "Stone well",
     "hp": "5/12 HP", "pack": "longsword, torch, hemp rope, iron key",
     "combat": "Combat: Drowned Watchman (6/14 HP, Bloodied, rusted gaff).", "stakes": "high",
     "label": "Kick Watchman (Nat 1 Fumble + 3 HP)",
     "action": "I try to kick the watchman backward into the well.",
     "table": "Athletics · d20 (1) + 3 vs DC 14 · Critical Failure (Natural 1)! Mishap costs 3 HP (5/12 HP)."},
    {"turn": 8, "room": "courtyard", "place": "Rain-Slick Courtyard",
     "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
     "npc": "Slain: Drowned Watchman", "standing_at": "Stone well",
     "hp": "5/12 HP", "pack": "longsword, torch, hemp rope, iron key",
     "combat": "Combat ends: Drowned Watchman is slain.", "stakes": "high",
     "label": "Finishing Blow (Nat 20 Crit · Slain)",
     "action": "I drive my longsword upward through the watchman's ribs.",
     "table": "Rowan scores a Critical Hit (Natural 20) on Drowned Watchman for 14 damage (Slain)."},
    {"turn": 9, "room": "courtyard", "place": "Rain-Slick Courtyard",
     "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
     "npc": "Nobody else is here (watchman corpse on stones)", "standing_at": "Cellar bulkhead",
     "hp": "5/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet", "combat": "", "stakes": "check",
     "label": "Loot Corpse & Unlock Cellar",
     "action": "I strip the watchman's silver signet ring and use Maren's key on the flooded cellar bulkhead.",
     "table": "Investigation · d20 (15) + 1 vs DC 11 · Success. Rowan takes silver signet."},

    # --- Act III: Flooded Cistern / Crypt ---
    {"turn": 10, "room": "cistern", "place": "Flooded Cistern",
     "desc": "Vaulted brick cellar knee-deep in brackish tidewater. Barnacled pillars hold up an iron grating.",
     "npc": "Nobody visible", "standing_at": "Flooded stair",
     "hp": "5/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet", "combat": "", "stakes": "low",
     "label": "Enter Flooded Cistern",
     "action": "I light my torch and wade down the mossy steps into the cistern.",
     "table": "No mechanical change."},
    {"turn": 11, "room": "cistern", "place": "Flooded Cistern",
     "desc": "Vaulted brick cellar knee-deep in brackish tidewater. Barnacled pillars hold up an iron grating.",
     "npc": "Nobody visible", "standing_at": "Barnacled pillar",
     "hp": "11/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet", "combat": "", "stakes": "low",
     "label": "Drink Healing Draught",
     "action": "I brace my back against a barnacled pillar and uncork a healing draught.",
     "table": "Rowan drinks Healing draught and recovers 6 HP (11/12 HP)."},
    {"turn": 12, "room": "cistern", "place": "Flooded Cistern",
     "desc": "Vaulted brick cellar knee-deep in brackish tidewater. Barnacled pillars hold up an iron grating.",
     "npc": "Nobody visible", "standing_at": "Iron sluice gate",
     "hp": "11/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet", "combat": "", "stakes": "check",
     "label": "Spot Tripwire Trap (Success)",
     "action": "I sweep the torch low over the water before stepping near the iron sluice gate.",
     "table": "Perception · d20 (18) + 2 vs DC 14 · Success. Spotted submerged harpoon tripwire."},
    {"turn": 13, "room": "cistern", "place": "Flooded Cistern",
     "desc": "Vaulted brick cellar knee-deep in brackish tidewater. Barnacled pillars hold up an iron grating.",
     "npc": "Nobody visible", "standing_at": "Iron sluice gate",
     "hp": "8/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet", "combat": "", "stakes": "high",
     "label": "Disarm Tripwire (Fail + 3 HP)",
     "action": "I try to wedge my dagger into the submerged trigger latch.",
     "table": "Sleight of Hand · d20 (5) + 1 vs DC 13 · Failure. Mishap costs 3 HP (8/12 HP)."},
    {"turn": 14, "room": "cistern", "place": "Flooded Cistern",
     "desc": "Vaulted brick cellar knee-deep in brackish tidewater. Barnacled pillars hold up an iron grating.",
     "npc": "Hostile: Salt Ghoul", "standing_at": "Iron sluice gate",
     "hp": "8/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet",
     "combat": "Combat: Salt Ghoul (12/12 HP, lunging from the sluice arch).", "stakes": "high",
     "label": "Ghoul Ambush — Slash Miss",
     "action": "I slash across the water at the pale ghoul scrambling through the sluice bars.",
     "table": "Rowan misses Salt Ghoul (d20 (7) + 5 vs AC 14)."},
    {"turn": 15, "room": "cistern", "place": "Flooded Cistern",
     "desc": "Vaulted brick cellar knee-deep in brackish tidewater. Barnacled pillars hold up an iron grating.",
     "npc": "Hostile: Salt Ghoul", "standing_at": "Iron sluice gate",
     "hp": "8/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet",
     "combat": "Combat: Salt Ghoul (3/12 HP, Bloodied, Prone).", "stakes": "high",
     "label": "Shield Bash & Slash (Hit + Prone)",
     "action": "I slam my shoulder into the ghoul and hack down as it splashes backward.",
     "table": "Rowan hits Salt Ghoul for 9 damage (d20 (16) + 5 vs AC 14 · Bloodied, Prone)."},
    {"turn": 16, "room": "cistern", "place": "Flooded Cistern",
     "desc": "Vaulted brick cellar knee-deep in brackish tidewater. Barnacled pillars hold up an iron grating.",
     "npc": "Slain: Salt Ghoul", "standing_at": "Sunken shrine",
     "hp": "8/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet, drowned ledger",
     "combat": "Combat ends: Salt Ghoul is slain.", "stakes": "high",
     "label": "Slay Ghoul & Claim Ledger",
     "action": "I pin the ghoul under the brackish water with my sword and wrench the oilskin ledger from its ribs.",
     "table": "Rowan hits Salt Ghoul for 6 damage (Slain). Rowan takes drowned ledger."},

    # --- Act IV: Return to Taproom ---
    {"turn": 17, "room": "taproom", "place": "The Drowned Lantern — Taproom",
     "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
     "npc": "Maren (tavern keeper behind the oak bar)", "standing_at": "Oak bar",
     "hp": "8/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet, drowned ledger",
     "combat": "", "stakes": "low",
     "label": "Return to Taproom With Ledger",
     "action": "I kick the taproom door open, dripping brine and blood, and drop the oilskin ledger onto Maren's bar.",
     "table": "No mechanical change."},
    {"turn": 18, "room": "taproom", "place": "The Drowned Lantern — Taproom",
     "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
     "npc": "Maren (tavern keeper behind the oak bar)", "standing_at": "Oak bar",
     "hp": "8/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet, drowned ledger",
     "combat": "", "stakes": "check",
     "label": "Confront Maren (Intimidation Fail)",
     "action": "I hold up the watchman's silver signet and demand to know how long she has been feeding the cistern.",
     "table": "Intimidation · d20 (4) + 1 vs DC 14 · Failure."},
    {"turn": 19, "room": "taproom", "place": "The Drowned Lantern — Taproom",
     "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
     "npc": "Maren (tavern keeper behind the oak bar)", "standing_at": "Oak bar",
     "hp": "8/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet, drowned ledger",
     "combat": "", "stakes": "check",
     "label": "Read Maren's Tell (Insight Success)",
     "action": "I stop shouting and watch her hands while she wipes the bar.",
     "table": "Insight · d20 (17) + 2 vs DC 13 · Success."},
    {"turn": 20, "room": "taproom", "place": "The Drowned Lantern — Taproom",
     "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
     "npc": "Maren (tavern keeper behind the oak bar)", "standing_at": "Hearthstones",
     "hp": "12/12 HP", "pack": "longsword, torch, hemp rope, iron key, silver signet, drowned ledger",
     "combat": "", "stakes": "low",
     "label": "Short Rest by Hearth",
     "action": "I pull a stool up to the hearth, bind my ribs, and dry the ledger pages by the embers.",
     "table": "Short rest restores Rowan to 12/12 HP."},
]

SAMPLING = {
    "gentle": {
        "temperature": 0.68,
        "min_p": 0.06,
        "top_p": 0.90,
        "repetition_penalty": 1.05,
        "repetition_context_size": 96,
        "presence_penalty": 0.0,
        "max_tokens": 96,
    },
    "gentle_alt": {
        "temperature": 0.76,
        "min_p": 0.06,
        "top_p": 0.92,
        "repetition_penalty": 1.05,
        "repetition_context_size": 96,
        "presence_penalty": 0.0,
        "max_tokens": 96,
    },
    "norep": {
        "temperature": 0.68,
        "min_p": 0.07,
        "top_p": 0.90,
        "repetition_penalty": 1.0,
        "repetition_context_size": 96,
        "presence_penalty": 0.0,
        "max_tokens": 96,
    },
    "norep_alt": {
        "temperature": 0.78,
        "min_p": 0.07,
        "top_p": 0.92,
        "repetition_penalty": 1.0,
        "repetition_context_size": 96,
        "presence_penalty": 0.0,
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
    cleaned = re.sub(r"\s+", " ", text).strip()
    if not cleaned:
        return ""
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


def call_base(base_url: str, prompt: str, preset: str) -> str:
    body = {
        "model": BASE_MODEL,
        "prompt": prompt,
        "stop": ["\nPlayer", "\nDM:", "\n\n", "\nGM:", "\nTable:"],
        **SAMPLING[preset],
    }
    res = post_json(f"{base_url}/completions", body)
    return clean_prose(res["choices"][0]["text"])


def call_instruct(base_url: str, prompt: str, max_tokens: int = 8, temp: float = 0.0) -> str:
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


def is_ramble(prose: str) -> bool:
    w = words(prose)
    if len(w) > 70:
        return True
    if prose and prose[-1] not in ".!?\"'":
        return True
    # Any single sentence > 40 words is a run-on
    for s in re.split(r"[.!?]+", prose):
        if len(words(s)) > 40:
            return True
    return False


def has_defect(prose: str, history: list[dict], turn: dict) -> str:
    w = words(prose)
    if len(w) < 4:
        return "short"
    if turn["room"] != "taproom" and "maren" in prose.lower():
        return "ghost"
    if is_ramble(prose):
        return "ramble"
    norm = prose.strip().lower()
    ng = ngrams(w, 6)
    if history:
        prev_w = words(history[-1]["dm"])
        if len(prev_w) >= 2 and w[:2] == prev_w[:2]:
            return "opener"
    for h in history[-8:]:
        prev = h["dm"].strip().lower()
        if norm == prev or SequenceMatcher(None, norm, prev).ratio() > 0.75:
            return "verbatim"
        if ng and (ng & ngrams(words(h["dm"]), 6)):
            return "ngram"
    return ""


def build_prompt(turn: dict, history: list[dict]) -> str:
    earlier = []
    same_room = []
    # Only include turns from the CURRENT continuous visit to this room!
    # (So returning to taproom on T17 doesn't drag in T1-T3 verbatim lines.)
    visit_start = len(history)
    for idx in range(len(history) - 1, -1, -1):
        if history[idx]["room"] == turn["room"]:
            visit_start = idx
        else:
            break
    for h in history[:visit_start]:
        earlier.append(h["label"])
    for h in history[visit_start:][-4:]:
        same_room.append(f"Player: {h['action']}\nTable: {h['table']}\nDM: {h['dm']}")

    recap = ("Earlier: " + "; ".join(earlier[-5:]) + ".\n") if earlier else ""
    combat_line = f"\n{turn['combat']}" if turn["combat"] else ""
    facts = (
        f"Place: {turn['place']}. {turn['desc']}\n"
        f"Present here: {turn['npc']}.\n"
        f"Hero: Rowan, Fighter ({turn['hp']}, pack: {turn['pack']}).\n"
        f"Standing right at: {turn['standing_at']}."
        f"{combat_line}"
    )
    sr = "\n".join(same_room)
    return (
        f"DM notes: {DM_NOTES}\n"
        f"{facts}\n"
        f"{recap}"
        f"\n{ONE_SHOT}\n\n"
        f"Current scene transcript:\n"
        f"{sr + chr(10) if sr else ''}"
        f"Player: {turn['action']}\n"
        f"Table: {turn['table']}\n"
        f"DM: "
    )


def fast_judge(base_url: str, turn: dict, c1: str, c2: str) -> int:
    prompt = (
        f"Pick the better DM narration (1 or 2) matching the Table ruling, present characters ({turn['npc']}), "
        f"and gritty fantasy tone. Reply ONLY 1 or 2.\n"
        f"Action: {turn['action']}\nTable: {turn['table']}\n1: {c1}\n2: {c2}\nBest:"
    )
    ans = call_instruct(base_url, prompt, max_tokens=4, temp=0.0)
    return 2 if "2" in ans else 1


def run_strategy(name: str, base_url: str) -> dict:
    history: list[dict] = []
    results = []
    t0_all = time.perf_counter()

    for turn in TURNS:
        t0 = time.perf_counter()
        prompt = build_prompt(turn, history)
        notes = ""

        if name in ("L1_gentle_adaptive_best2", "L3_norep_adaptive_best2"):
            p1 = "gentle" if name.startswith("L1") else "norep"
            p2 = "gentle_alt" if name.startswith("L1") else "norep_alt"
            if turn["stakes"] == "low":
                dm = call_base(base_url, prompt, p1)
                d = has_defect(dm, history, turn)
                if d:
                    notes = f"low_retry({d})"
                    dm2 = call_base(base_url, prompt, p2)
                    if not has_defect(dm2, history, turn):
                        dm = dm2
                else:
                    notes = "fast_1x"
            else:
                c1 = call_base(base_url, prompt, p1)
                c2 = call_base(base_url, prompt, p2)
                d1 = has_defect(c1, history, turn)
                d2 = has_defect(c2, history, turn)
                if d1 and not d2:
                    dm = c2
                    notes = f"auto_c2(c1:{d1})"
                elif d2 and not d1:
                    dm = c1
                    notes = f"auto_c1(c2:{d2})"
                else:
                    pick = fast_judge(base_url, turn, c1, c2)
                    dm = c1 if pick == 1 else c2
                    notes = f"judge={pick}"

        elif name == "L2_gentle_guardrail_fast":
            dm = call_base(base_url, prompt, "gentle")
            d = has_defect(dm, history, turn)
            if d:
                dm2 = call_base(base_url, prompt, "gentle_alt")
                if not has_defect(dm2, history, turn):
                    dm = dm2
            rev_prompt = (
                "Check if Draft DM contradicts the Table ruling, invents absent characters "
                f"(present: {turn['npc']}), or rambles nonsensically. If good, reply ONLY: OK\n"
                "Otherwise reply with a crisp 2-sentence gritty rewrite (NEVER mention HP/DC/AC numbers).\n"
                f"Action: {turn['action']}\nTable: {turn['table']}\nDraft DM: {dm}"
            )
            rev = call_instruct(base_url, rev_prompt, max_tokens=100, temp=0.1)
            if rev.upper().startswith("OK"):
                notes = "guard_ok"
            else:
                notes = "guard_rev"
                dm = clean_prose(rev)

        dt = time.perf_counter() - t0
        defect = has_defect(dm, history, turn)
        ghost = turn["room"] != "taproom" and ("maren" in dm.lower())
        leak = bool(re.search(r"\b(\d+/\d+\s*hp|\d+\s*hp|dc\s*\d+|ac\s*\d+|d20)\b", dm, re.I))
        ramble = is_ramble(dm)
        wc = len(words(dm))

        entry = {
            "turn": turn["turn"],
            "room": turn["room"],
            "label": turn["label"],
            "action": turn["action"],
            "table": turn["table"],
            "dm": dm,
            "sec": round(dt, 2),
            "defect": defect,
            "ghost": ghost,
            "leak": leak,
            "ramble": ramble,
            "wc": wc,
            "notes": notes,
        }
        history.append(entry)
        results.append(entry)
        tag = f"[{defect}] " if defect else ""
        print(f"  [{name}] T{turn['turn']:02d} ({dt:.1f}s, {wc}w) {tag}{dm}", flush=True)

    total = round(time.perf_counter() - t0_all, 2)
    return {
        "strategy": name,
        "total_sec": total,
        "avg_sec": round(total / len(results), 2),
        "ghosts": sum(1 for r in results if r["ghost"]),
        "reps": sum(1 for r in results if r["defect"] in ("verbatim", "ngram", "opener")),
        "leaks": sum(1 for r in results if r["leak"]),
        "rambles": sum(1 for r in results if r["ramble"]),
        "avg_words": round(sum(r["wc"] for r in results) / len(results), 1),
        "turns": results,
    }


def write_report(runs: list[dict], out_path: Path) -> None:
    lines = ["# 20-Turn Long-Horizon Simulation Benchmark\n"]
    lines.append(f"- **Base:** `{BASE_MODEL}` (`max_tokens=96`)\n- **Instruct:** `{INSTRUCT_MODEL}`\n")
    lines.append("| Strategy | Avg/Turn (s) | Ghosts | Reps | Leaks | Rambles | Avg Words |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|")
    for r in runs:
        lines.append(
            f"| `{r['strategy']}` | **{r['avg_sec']}s** | {r['ghosts']} | {r['reps']} | {r['leaks']} | {r['rambles']} | {r['avg_words']} |"
        )
    lines.append("")
    for r in runs:
        lines.append(f"## `{r['strategy']}` (avg {r['avg_sec']}s/turn)\n")
        for t in r["turns"]:
            badge = f" `{t['defect'].upper()}`" if t["defect"] else ""
            lines.append(f"**T{t['turn']:02d} · {t['label']}** ({t['sec']}s, {t['wc']}w){badge}")
            lines.append(f"- *Table:* `{t['table']}` · `{t['notes']}`")
            lines.append(f"- **DM:** {t['dm']}\n")
    out_path.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8298)
    ap.add_argument("--out", default=str(ROOT / "tools" / "last_long_report.md"))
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
        "L1_gentle_adaptive_best2",
        "L2_gentle_guardrail_fast",
        "L3_norep_adaptive_best2",
    ]
    try:
        runs = []
        for s in strategies:
            print(f"\n=== Running {s} (20 turns) ===", flush=True)
            runs.append(run_strategy(s, base_url))
        out_path = Path(args.out)
        write_report(runs, out_path)
        print(f"\nSaved 20-turn report to {out_path}", flush=True)
    finally:
        if proc is not None:
            proc.send_signal(signal.SIGTERM)
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()


if __name__ == "__main__":
    main()
