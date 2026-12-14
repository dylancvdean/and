# Milestone 7: Hardening, Encrypted Multiplayer & v1 Release

**Status:** Scoped & Locked  
**Depends on:** [M1](m1-entities.md) – [M6](m6-client-25d.md)

---

## 1. LAN + Internet-Ready Encrypted Multiplayer

Upgrade the existing unencrypted LAN ENet transport to production-grade co-op play:

- **Encrypted, Authenticated Transport:** Wrap ENet with **DTLS/TLS** (Godot `ENetMultiplayerPeer` + `TLSOptions` / authenticated handshake) so campaigns can be hosted safely over the public Internet as well as LAN.
- **Invite Codes & Relay/NAT Support:** Clean host-join flow with session invite tokens, password/allowlist protection, and optional relay/STUN fallback for players behind strict NATs.
- **Seat Recovery & Host Controls:**
  - Signed reconnect tokens with host-approved seat reclaim (so a dropped player or new machine can reclaim their character cleanly).
  - Host moderation controls: kick/pause, assign/reassign AI companions to seats, toggle per-campaign grounding mode, and manage turn contention gracefully (queued/locked turns instead of silently dropped concurrent actions).
- **Multiplayer Dialogue & Eavesdropping:** When one player talks to an NPC, other party members in the same site can eavesdrop live on the Dialogue Stage and see inline dice rolls in real time (BG3 co-op style).

---

## 2. Visual Loom Tree & Long-Campaign Stability

- **Visual State Loom UI:** Upgrade `client/loom.gd` into an interactive **branch tree** showing timeline forks, dice outcomes, and retention/pruning controls, while preserving strict authoritative state integrity across branches.
- **Crash-Recovery & Atomic Persistence:** Verify interrupted-write recovery, dropped-packet resync, and disk-backed Chronicle/journal page integrity under abrupt process termination.
- **100-Hour Soak & Balance Gauntlets:**
  - Automated multi-hundred-turn headless soak tests exercising every SRD class (levels 1–12), combat balance curves, offscreen faction escalation, dynamic site expansion, and Tier-2/Tier-3 memory retrieval latency.

---

## 3. Cross-Platform Hardware Benchmarks & Inference Polish

- **Verified Tier Matrix:** Benchmark real weights across:
  - Apple Silicon MLX (128 GB+ flagship tier, 32–64 GB mid-tier, 16 GB degraded fallback)
  - NVIDIA CUDA (16 GB / 24 GB / 48 GB+)
  - AMD Vulkan (16 GB RX 7800 XT and similar)
  - Remote OpenAI-compatible APIs (cloud frontier models)
- **Hardware-Aware Work Queue & Graceful Degradation:** Measure latency, peak VRAM/unified memory, and KV-cache hit rates; ensure degraded GPU tiers automatically use compact Instruct schemas and appropriate context caps without crashing.

---

## 4. v1 Release Packaging & Compliance

- **Signed Redistributable Builds:** Reproducible build pipelines for **macOS** (signed/notarized `.app`/`.dmg`), **Windows** (signed installer/zip), and **Linux** (AppImage/tarball) bundling Godot export templates and runtime diagnostics.
- **License & Attribution Ledger:** Complete `LICENSES.md` covering MIT engine code, **CC-BY-4.0 SRD 5.1/5.2** attribution, pinned `llama.cpp` / MLX / TTS runtimes, and 3D/sprite/audio asset licenses.
- **First-Run Diagnostics:** Automatic check of GPU/memory fit, model download/verification, remote API key test, and audio/TTS readiness.

---

## 5. M7 Exit Criteria & Release Gates

1. **Encrypted Multi-Process Network Test:** Reconnect, seat-reclaim, dropped-packet recovery, and co-op dialogue eavesdropping pass over DTLS/TLS with 4 concurrent seats.
2. **Abrupt Shutdown Recovery Test:** Killing the host mid-turn or mid-page-archive leaves the campaign save loadable with zero corruption.
3. **Cross-Platform Benchmark Sign-Off:** Documented latency (TTFT < 2.5s on flagship local & API tiers), memory fit, and 100-turn gauntlet pass rates on macOS, Windows, and Linux.
4. **Clean Install Smoke Test:** Fresh install on each OS downloads/connects models, creates a custom-preset campaign, plays exploration + dialogue check + combat + save/reload cleanly.
