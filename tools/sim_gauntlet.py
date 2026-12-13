#!/usr/bin/env python3
"""200-turn campaign endurance gauntlet for L1_gentle_adaptive_best2.

Simulates a full 10-act dark-fantasy campaign across 8 distinct locations with
recurring NPCs, room returns, combat, crits/fumbles, traps, dialogue, loot, and rests.
Tracks latency, ghosting, n-gram repeats, opener locks, rambles, and mechanical leaks
across 50-turn quartiles to verify zero long-horizon drift.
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

ROOMS = {
    "taproom": {
        "place": "The Drowned Lantern — Taproom",
        "desc": "Low-beamed harbor tavern smelling of wet wool, tallow smoke, and sour ale.",
        "npc": "Maren (tavern keeper behind the oak bar)",
        "resident_token": "maren",
    },
    "courtyard": {
        "place": "Rain-Slick Courtyard",
        "desc": "Empty walled cobble yard behind the tavern. Sea-fog curls around an iron-bound stone well.",
        "npc": "Nobody else is here",
        "resident_token": "",
    },
    "cistern": {
        "place": "Flooded Cistern",
        "desc": "Vaulted brick cellar knee-deep in brackish tidewater with barnacled pillars and an iron sluice.",
        "npc": "Nobody visible",
        "resident_token": "",
    },
    "quay": {
        "place": "Rotten Timber Quay",
        "desc": "Slick pilings jutting into black harbor water under swaying iron lanterns and thick salt fog.",
        "npc": "Voss (one-eyed ferryman coiling tarred hawser)",
        "resident_token": "voss",
    },
    "watchhouse": {
        "place": "Old Harbor Watchhouse",
        "desc": "Drafty stone guardroom lined with salt-pitted halberds, ledger shelves, and barred windows.",
        "npc": "Corvus (grizzled watch captain nursing a tin cup)",
        "resident_token": "corvus",
    },
    "crypt": {
        "place": "Tide-Worn Bone Crypt",
        "desc": "Low granite alcoves packed with driftwood coffins and pale sea-salt crusts.",
        "npc": "Nobody living is here",
        "resident_token": "",
    },
    "lighthouse": {
        "place": "Cracked Sea-Tower",
        "desc": "Spiral stair of wet slate climbing toward a cold brass reflector and shattered storm-glass.",
        "npc": "Ossian (blind lamp-keeper tending an iron brazier)",
        "resident_token": "ossian",
    },
    "marsh": {
        "place": "Drowned Salt Marsh",
        "desc": "Sunken causeway of mossy flagstones winding between black reed pools and leaning gibbets.",
        "npc": "Nobody else is here",
        "resident_token": "",
    },
}

ALL_RESIDENT_TOKENS = {"maren", "voss", "corvus", "ossian"}

# 10 varied 20-turn scenario templates cycling through all 8 rooms, returning to hubs,
# escalating encounters, and varying actions so all 200 turns are distinct.
ACTS = [
    ("taproom", "courtyard", "Drowned Watchman", "rusted gaff", "silver signet", "iron key"),
    ("cistern", "quay", "Salt Ghoul", "hooked claws", "oilskin ledger", "brass sluice-wheel"),
    ("watchhouse", "marsh", "Bog Stalker", "bone spear", "wax-sealed writ", "watchman's lantern"),
    ("crypt", "taproom", "Barrow Warg", "jagged fangs", "tarnished chalice", "grave-iron ring"),
    ("lighthouse", "quay", "Storm Harpy", "talons", "cracked prism", "signal flare"),
    ("marsh", "crypt", "Sunken Knight", "barnacle-crusted flail", "rusted gorget", "amber talisman"),
    ("cistern", "watchhouse", "Tide Leech", "barbed maw", "smuggler's manifest", "copper seal"),
    ("courtyard", "lighthouse", "Flesh Golem", "iron anchor", "storm-glass lens", "oiled chain"),
    ("crypt", "marsh", "Drowned Priest", "censer chain", "bone reliquary", "ash-stained scroll"),
    ("quay", "taproom", "Harbor Revenant", "boarding axe", "captain's compass", "black pearl"),
]


def build_200_turns() -> list[dict]:
    turns = []
    tnum = 0
    hp = 14
    max_hp = 14
    pack = ["longsword", "torch", "hemp rope", "healing draught"]

    for act_idx, (r_hub, r_wild, foe, weapon, loot, key_item) in enumerate(ACTS, 1):
        hub = ROOMS[r_hub]
        wild = ROOMS[r_wild]
        npc_name = hub["npc"].split("(")[0].strip() if hub["resident_token"] else "the shadows"
        foe_hp = 14 + (act_idx % 3) * 2
        half_hp = foe_hp // 2

        act_steps = [
            # 1-5: Hub arrival, observation, dialogue/investigation, prep
            (r_hub, "Threshold", "low", f"Act {act_idx}: Enter {hub['place']}",
             f"I step into {hub['place']} and shake the rain off my cloak.",
             "No mechanical change.", ""),
            (r_hub, "Hearth & tables", "check", f"Act {act_idx}: Scan {r_hub}",
             f"I scan the dim corners of {hub['place']} for anyone watching or hiding.",
             f"Perception · d20 ({13 + (act_idx % 6)}) + 2 vs DC 12 · Success.", ""),
            (r_hub, "Counter / post", "check", f"Act {act_idx}: Question {npc_name}",
             (f"I lean in and ask {npc_name} what they know about the {foe} sighted near {wild['place']}."
              if hub["resident_token"]
              else f"I examine the fresh drag marks and wet footprints leading toward {wild['place']}."),
             f"Persuasion · d20 ({12 + (act_idx % 7)}) + 1 vs DC 13 · {'Success' if act_idx % 3 != 0 else 'Failure'}.", ""),
            (r_hub, "Locked chest", "check", f"Act {act_idx}: Search for {key_item}",
             f"I pry at a salt-warped locker tucked under the floorboards looking for supplies.",
             f"Investigation · d20 ({14 + (act_idx % 5)}) + 1 vs DC 12 · Success. Rowan takes {key_item}.", ""),
            (r_hub, "Doorway", "low", f"Act {act_idx}: Depart for {r_wild}",
             f"I stow the {key_item}, check my sword belt, and head out toward {wild['place']}.",
             "No mechanical change.", ""),

            # 6-10: Wild location exploration, trap, risky stunt + mishap, stealth
            (r_wild, "Outer edge", "low", f"Act {act_idx}: Enter {wild['place']}",
             f"I step into {wild['place']} with my torch raised against the sea-fog.",
             "No mechanical change.", ""),
            (r_wild, "Narrow ledge", "check", f"Act {act_idx}: Spot hazard",
             f"I sweep the torchlight low across the slick stones ahead for traps or loose masonry.",
             f"Perception · d20 ({15 + (act_idx % 4)}) + 2 vs DC 13 · Success. Spotted loose footing and wire snare.", ""),
            (r_wild, "Sunken pit", "high", f"Act {act_idx}: Risky leap (Fail + Mishap)",
             f"I try to vault across the flooded fissure using my {key_item} for leverage.",
             "__MISHAP_4__", ""),
            (r_wild, "Stone arch", "check", f"Act {act_idx}: Disarm / climb",
             f"I brace my boots against the wet masonry and try to haul myself onto the dry ledge.",
             f"Athletics · d20 ({11 + (act_idx % 8)}) + 3 vs DC 12 · Success.", ""),
            (r_wild, "Fog bank", "check", f"Act {act_idx}: Stealth approach",
             f"I crouch behind a barnacled stone block and creep closer to the scraping sound ahead.",
             f"Stealth · d20 ({5 + (act_idx % 4)}) + 1 vs DC 13 · Failure. The {foe} spots you.", ""),

            # 11-16: Multi-round combat (miss, hit/bloodied, nat-1 fumble, heal, crit/slay, loot)
            (r_wild, "Slick flagstones", "high", f"Act {act_idx}: Opening slash (Miss)",
             f"I lunge forward and swing my longsword at the {foe} emerging with its {weapon}.",
             f"Rowan misses {foe} (d20 ({6 + (act_idx % 4)}) + 5 vs AC 14).",
             f"Combat: {foe} ({foe_hp}/{foe_hp} HP, armed with {weapon})."),
            (r_wild, "Slick flagstones", "high", f"Act {act_idx}: Heavy strike (Bloodied)",
             f"I sidestep the {weapon} and drive a two-handed cut into the {foe}'s flank.",
             f"Rowan hits {foe} for {half_hp} damage (d20 ({15 + (act_idx % 4)}) + 5 vs AC 14 · Bloodied).",
             f"Combat: {foe} ({foe_hp - half_hp}/{foe_hp} HP, Bloodied, {weapon})."),
            (r_wild, "Slick flagstones", "high", f"Act {act_idx}: Shove attempt (Nat 1 Fumble)",
             f"I drop my shoulder and try to shove the {foe} backward off the wet stones.",
             "__FUMBLE_3__",
             f"Combat: {foe} ({foe_hp - half_hp}/{foe_hp} HP, Bloodied, {weapon})."),
            (r_wild, "Broken pillar", "low", f"Act {act_idx}: Catch breath & draught",
             f"I roll behind a damp pillar and gulp a healing draught while the {foe} circles.",
             "__HEAL_6__",
             f"Combat: {foe} ({foe_hp - half_hp}/{foe_hp} HP, Bloodied, {weapon})."),
            (r_wild, "Slick flagstones", "high", f"Act {act_idx}: Finishing blow (Nat 20 Crit)",
             f"I spring from cover and drive my longsword straight through the {foe}'s guard.",
             f"Rowan scores a Critical Hit (Natural 20) on {foe} for {foe_hp} damage (Slain).",
             f"Combat ends: {foe} is slain."),
            (r_wild, "Fallen foe", "check", f"Act {act_idx}: Loot {loot}",
             f"I wipe my blade on wet rags and search the slain {foe} for anything worth taking.",
             f"Investigation · d20 ({14 + (act_idx % 5)}) + 1 vs DC 11 · Success. Rowan takes {loot}.", ""),

            # 17-20: Return to hub, show trophy, insight/dialogue, short rest
            (r_hub, "Threshold", "low", f"Act {act_idx}: Return to {r_hub}",
             f"I push back into {hub['place']}, soaked and mud-streaked, holding up the {loot}.",
             "No mechanical change.", ""),
            (r_hub, "Counter / post", "check", f"Act {act_idx}: Press {npc_name}",
             (f"I set the {loot} down in front of {npc_name} and demand to know who sent the {foe}."
              if hub["resident_token"]
              else f"I lay the {loot} beside the lantern and study its markings for a maker's stamp."),
             f"Intimidation · d20 ({4 + (act_idx % 5)}) + 1 vs DC 14 · Failure.", ""),
            (r_hub, "Counter / post", "check", f"Act {act_idx}: Read tell / clue",
             (f"I lower my voice and watch {npc_name}'s hands for a nervous tell."
              if hub["resident_token"]
              else f"I scrape the salt crust off the {loot} with my thumbnail to read the engraving."),
             f"Insight · d20 ({16 + (act_idx % 4)}) + 2 vs DC 13 · Success.", ""),
            (r_hub, "Hearth / bench", "low", f"Act {act_idx}: Short rest",
             f"I sit by the warmth, bind my bruised ribs, and oil the damp steel of my sword.",
             "__REST__", ""),
        ]

        for room_id, standing, stakes, label, action, table, combat in act_steps:
            tnum += 1
            r = ROOMS[room_id]
            if table == "__MISHAP_4__":
                hp = max(1, hp - 4)
                table = f"Acrobatics · d20 ({4 + (act_idx % 4)}) + 1 vs DC 13 · Failure. Mishap costs 4 HP ({hp}/{max_hp} HP)."
            elif table == "__FUMBLE_3__":
                hp = max(1, hp - 3)
                table = f"Athletics · d20 (1) + 3 vs DC 14 · Critical Failure (Natural 1)! Mishap costs 3 HP ({hp}/{max_hp} HP)."
            elif table == "__HEAL_6__":
                hp = min(max_hp, hp + 6)
                table = f"Rowan drinks Healing draught and recovers 6 HP ({hp}/{max_hp} HP)."
            elif table == "__REST__":
                hp = max_hp
                table = f"Short rest restores Rowan to {hp}/{max_hp} HP."
            if f"takes {key_item}" in table and key_item not in pack:
                pack.append(key_item)
            if f"takes {loot}" in table and loot not in pack:
                pack.append(loot)
            npc_here = f"Hostile: {foe}" if combat.startswith("Combat:") else r["npc"]
            turns.append({
                "turn": tnum,
                "room": room_id,
                "place": r["place"],
                "desc": r["desc"],
                "npc": npc_here,
                "resident_token": r["resident_token"],
                "standing_at": standing,
                "hp": f"{hp}/{max_hp} HP",
                "pack": ", ".join(pack[-6:]),
                "combat": combat,
                "stakes": stakes,
                "label": label,
                "action": action,
                "table": table,
            })
    return turns


SAMPLING_1 = {
    "temperature": 0.72,
    "min_p": 0.06,
    "top_p": 0.90,
    "repetition_penalty": 1.05,
    "repetition_context_size": 96,
    "presence_penalty": 0.0,
    "max_tokens": 96,
}
SAMPLING_2 = {
    **SAMPLING_1,
    "temperature": 0.78,
    "top_p": 0.92,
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


def call_base(base_url: str, prompt: str, cfg: dict) -> str:
    body = {
        "model": BASE_MODEL,
        "prompt": prompt,
        "stop": ["\nPlayer", "\nDM:", "\n\n", "\nGM:", "\nTable:"],
        **cfg,
    }
    res = post_json(f"{base_url}/completions", body)
    return clean_prose(res["choices"][0]["text"])


def call_instruct(base_url: str, prompt: str, max_tokens: int = 4) -> str:
    body = {
        "model": INSTRUCT_MODEL,
        "messages": [{"role": "user", "content": prompt}],
        "temperature": 0.0,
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
    for s in re.split(r"[.!?]+", prose):
        if len(words(s)) > 40:
            return True
    return False


def has_ghost(prose: str, turn: dict) -> bool:
    absent = ALL_RESIDENT_TOKENS - ({turn["resident_token"]} if turn["resident_token"] else set())
    wset = set(words(prose))
    # Ignore if the absent NPC's name was explicitly mentioned in the player's action
    act_w = set(words(turn["action"]))
    return bool((absent - act_w) & wset)


def has_defect(prose: str, history: list[dict], turn: dict) -> str:
    w = words(prose)
    if len(w) < 4:
        return "short"
    if has_ghost(prose, turn):
        return "ghost"
    if is_ramble(prose):
        return "ramble"
    if re.search(r"\b(\d+/\d+\s*hp|\d+\s*hp|dc\s*\d+|ac\s*\d+|d20)\b", prose, re.I):
        return "leak"
    norm = prose.strip().lower()
    ng = ngrams(w, 6)
    if history:
        prev_w = words(history[-1]["dm"])
        if len(prev_w) >= 2 and w[:2] == prev_w[:2]:
            return "opener"
    for h in history[-10:]:
        prev = h["dm"].strip().lower()
        if norm == prev or SequenceMatcher(None, norm, prev).ratio() > 0.75:
            return "verbatim"
        if ng and (ng & ngrams(words(h["dm"]), 6)):
            return "ngram"
    return ""


def build_prompt(turn: dict, history: list[dict], flush_dm: bool = False) -> str:
    visit_start = len(history)
    for idx in range(len(history) - 1, -1, -1):
        if history[idx]["room"] == turn["room"]:
            visit_start = idx
        else:
            break
    if flush_dm:
        earlier = [h["label"] for h in history]
        same_room = []
    else:
        visit_hist = history[visit_start:]
        earlier = [h["label"] for h in history[:visit_start]] + [h["label"] for h in visit_hist[:-2]]
        same_room = [
            f"Player: {h['action']}\nTable: {h['table']}\nDM: {h['dm']}"
            for h in visit_hist[-2:]
        ]
    recap = ("Earlier: " + "; ".join(earlier[-6:]) + ".\n") if earlier else ""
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
    ans = call_instruct(base_url, prompt, max_tokens=4)
    return 2 if "2" in ans else 1


def write_report(results: list[dict], out_path: Path, total_sec: float) -> None:
    n = len(results)
    lines = [f"# 200-Turn Campaign Gauntlet (`L1_gentle_adaptive_best2`)\n"]
    lines.append(f"- **Completed turns:** {n} | **Total time:** {round(total_sec, 1)}s | **Avg/turn:** **{round(total_sec / max(1, n), 2)}s**\n")
    lines.append("## Quartile Stability (50-Turn Buckets)\n")
    lines.append("| Turns | Avg/Turn (s) | Ghosts | Reps | Opener | Leaks | Rambles | Avg Words | Defects |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|")
    for start in range(0, n, 50):
        chunk = results[start : start + 50]
        if not chunk:
            continue
        avg_s = round(sum(r["sec"] for r in chunk) / len(chunk), 2)
        ghosts = sum(1 for r in chunk if r["defect"] == "ghost")
        reps = sum(1 for r in chunk if r["defect"] in ("verbatim", "ngram"))
        openers = sum(1 for r in chunk if r["defect"] == "opener")
        leaks = sum(1 for r in chunk if r["defect"] == "leak")
        rambles = sum(1 for r in chunk if r["defect"] == "ramble")
        avg_w = round(sum(r["wc"] for r in chunk) / len(chunk), 1)
        defs = sum(1 for r in chunk if r["defect"])
        lines.append(
            f"| T{start+1:03d}–T{start+len(chunk):03d} | **{avg_s}s** | {ghosts} | {reps} | {openers} | {leaks} | {rambles} | {avg_w}w | {defs} |"
        )
    # Overall row
    avg_s = round(sum(r["sec"] for r in results) / max(1, n), 2)
    ghosts = sum(1 for r in results if r["defect"] == "ghost")
    reps = sum(1 for r in results if r["defect"] in ("verbatim", "ngram"))
    openers = sum(1 for r in results if r["defect"] == "opener")
    leaks = sum(1 for r in results if r["defect"] == "leak")
    rambles = sum(1 for r in results if r["defect"] == "ramble")
    avg_w = round(sum(r["wc"] for r in results) / max(1, n), 1)
    defs = sum(1 for r in results if r["defect"])
    lines.append(
        f"| **ALL ({n})** | **{avg_s}s** | **{ghosts}** | **{reps}** | **{openers}** | **{leaks}** | **{rambles}** | **{avg_w}w** | **{defs}** |"
    )

    # List any defects explicitly so they are impossible to miss
    bad = [r for r in results if r["defect"]]
    lines.append(f"\n## Flagged Turns ({len(bad)} / {n})\n")
    if not bad:
        lines.append("None! 100% defect-free across all turns.\n")
    else:
        for r in bad:
            lines.append(f"- **T{r['turn']:03d}** (`{r['defect']}`, {r['sec']}s, `{r['notes']}`): {r['dm']}")
        lines.append("")

    # Full transcript
    lines.append("## Full Transcript\n")
    for r in results:
        tag = f" `{r['defect'].upper()}`" if r["defect"] else ""
        lines.append(f"**T{r['turn']:03d} · {r['label']}** ({r['sec']}s, {r['wc']}w, `{r['notes']}`){tag}")
        lines.append(f"- *Table:* `{r['table']}`")
        lines.append(f"- **DM:** {r['dm']}\n")
    out_path.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8299)
    ap.add_argument("--turns", type=int, default=200)
    ap.add_argument("--out", default=str(ROOT / "tools" / "last_gauntlet_report.md"))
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

    turns = build_200_turns()[: args.turns]
    out_path = Path(args.out)
    history: list[dict] = []
    t0_all = time.perf_counter()

    try:
        for turn in turns:
            t0 = time.perf_counter()
            prompt = build_prompt(turn, history)
            notes = ""

            if turn["stakes"] == "low":
                dm = call_base(base_url, prompt, SAMPLING_1)
                d = has_defect(dm, history, turn)
                if d:
                    notes = f"low_flush({d})"
                    flush_prompt = build_prompt(turn, history, flush_dm=True)
                    dm2 = call_base(base_url, flush_prompt, SAMPLING_2)
                    if not has_defect(dm2, history, turn):
                        dm = dm2
                else:
                    notes = "fast_1x"
            else:
                c1 = call_base(base_url, prompt, SAMPLING_1)
                c2 = call_base(base_url, prompt, SAMPLING_2)
                d1 = has_defect(c1, history, turn)
                d2 = has_defect(c2, history, turn)
                if d1 and not d2:
                    dm = c2
                    notes = f"auto_c2(c1:{d1})"
                elif d2 and not d1:
                    dm = c1
                    notes = f"auto_c1(c2:{d2})"
                elif d1 and d2:
                    # Context-flush rescue: drop raw DM lines so induction heads have nothing to copy
                    flush_prompt = build_prompt(turn, history, flush_dm=True)
                    c3 = call_base(base_url, flush_prompt, SAMPLING_2)
                    if not has_defect(c3, history, turn):
                        dm = c3
                        notes = f"flush_c3({d1},{d2})"
                    else:
                        pick = fast_judge(base_url, turn, c1, c2)
                        dm = c1 if pick == 1 else c2
                        notes = f"both_def({d1},{d2})->j{pick}"
                else:
                    pick = fast_judge(base_url, turn, c1, c2)
                    dm = c1 if pick == 1 else c2
                    notes = f"judge={pick}"

            dt = time.perf_counter() - t0
            defect = has_defect(dm, history, turn)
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
                "wc": wc,
                "notes": notes,
            }
            history.append(entry)
            if turn["turn"] % 10 == 0 or defect:
                elapsed = time.perf_counter() - t0_all
                defs_so_far = sum(1 for h in history if h["defect"])
                tag = f" [DEFECT:{defect}]" if defect else ""
                print(
                    f"  T{turn['turn']:03d}/{len(turns)} ({dt:.1f}s | avg {elapsed/len(history):.2f}s | defs {defs_so_far}){tag} {dm[:110]}",
                    flush=True,
                )
            if turn["turn"] % 25 == 0:
                write_report(history, out_path, time.perf_counter() - t0_all)

        total = time.perf_counter() - t0_all
        write_report(history, out_path, total)
        print(f"\nDONE 200-turn gauntlet in {total:.1f}s (avg {total/len(history):.2f}s/turn). Report: {out_path}", flush=True)
    finally:
        if proc is not None:
            proc.send_signal(signal.SIGTERM)
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()


if __name__ == "__main__":
    main()
