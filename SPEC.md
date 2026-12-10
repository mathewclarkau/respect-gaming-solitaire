# Respect Gaming — Solitaire

**Product spec v1.0 — 2026-12-10. Status: APPROVED for v1 build.**
Owner: Mat Clark. Built with the orch-factory chain: MiniMax M4 (orchestrator) → GLM 5.4 (leader) → DeepSeek 4.1 Flash (builder).

---

## 1. Why this exists

Microsoft Solitaire was free from Windows 3.0 (1990) to Windows 7 (2009). On Windows 11 it
shows mattress ads and charges $19.99/year to remove them — and paying users report ads
coming back. (Source: windowslatest.com, 2026-12-09.)

**Respect Gaming** is the answer: classic games, done with respect. No ads. No tracking. No
telemetry. No dark patterns. No pay-to-continue. No daily-login guilt hooks. A Patreon for
people who want to support the work — never a gate in front of the game.

### Brand charter (applies to every Respect Gaming product, non-negotiable)

1. **Zero network calls.** The game ships with no analytics, no crash reporting, no remote
   config, no "phone home" of any kind. Verifiable by grepping the source for network APIs.
2. **No advertising.** Ever. Not in menus, not between rounds, not "sponsored content".
3. **No dark patterns.** No countdown timers pressuring purchase, no loss-faked prompts, no
   streak-guilt, no paywalled core gameplay, no manipulative UX copy.
4. **The game is complete.** Anything you can do, you can do for free, offline, forever.
5. **Support is voluntary.** A "Support us" link in the menu opens the Patreon page — one
   click, unobtrusive, never a nag screen.
6. **Your saves are yours.** Local files only, human-inspectable, no cloud lock-in.

## 2. The game

A charming 8-bit/16-bit Solitaire. Vampire Survivors energy: chunky pixels, saturated
palette, juicy feedback, numbers going up, and a roguelike twist that makes "one more deal"
irresistible — earned with craft, not exploits.

### 2.1 Modes

**Classic (Vanilla Solitaire)**
- Klondike: 52-card deck, 7 tableau columns (1..7 down, top face-up), stock + waste, 4 foundations.
- Draw 1 and Draw 3 selectable in settings.
- Full rule enforcement: alternating colors descending on tableau, ascending same-suit on foundations,
  kings only on empty columns, stock redeal per draw mode.
- Undo (unlimited, local), restart, hint (highlights one legal move).
- Win detection + the classic cascade celebration animation.
- Auto-complete button appears when all cards are face-up and no stock remains.

**Roguelike ("Midnight Deck")**
- A run = a chain of deals that escalates. Win a deal → clear the floor → choose 1 of 3
  relic upgrades → next deal has one more hard rule from the Floor Deck. Lose a deal →
  run ends, score recorded.
- **Relics (v1 set, minimum 8):**
  1. *Fanged Ace* — one ace per run can sit on any card.
  2. *Third Eye* — you may peek at the next 3 stock cards (one use per deal).
  3. *Bat Wings* — one free undo per deal that doesn't count against score.
  4. *Garlic Ward* — the first deal-loss per run is forgiven (deal restarts).
  5. *Coffin Double* — each completed foundation scores double XP for that floor.
  6. *Blood Moon* — +50% XP, but the Floor Deck adds one extra hard rule.
  7. *Séance* — after each redeal, the stock's top card is revealed.
  8. *Mirror Deck* — one face-down tableau card per deal may be flipped freely.
  9. *Grave Deal* — once per deal, move any one card from waste back to stock.
  10. *Rat King* — two kings may stack on one another once per deal.
- **Floor Deck (escalating rules, draw 2 per floor after floor 1):**
  - *Fog* — face-down tableau cards cycle randomly on each redeal.
  - *Cursed Stock* — stock redeals are limited to N.
  - *Hexed Suits* — one random suit won't stack on tableau this deal.
  - *Dusk* — move timer: deal must finish within N minutes (relaxed, no fake urgency —
    timer visible and generous; time-out ends the run, never costs money).
  - *Vampire* — every 3rd move drains 5 XP.
- **XP/score:** XP per card to foundation, floor-clear bonus, relic multipliers. Best run
  and total-XP persist locally (`user://saves/runs.json`).
- Rogue mode shares the same Klondike core — relics and floor rules are modifiers on the
  same rules engine, not a fork.

### 2.2 Look and feel

- **Aesthetic:** 8-bit/16-bit pixel art. Card sprites, table felt, UI chrome all pixel-styled
  at a base resolution (640×360 design res, integer-scaled up, nearest-neighbour filter).
- **Palette:** deep purple night + crimson + gold accents (Vampire Survivors adjacent), with
  a moonlit-forest felt background for classic mode.
- **Animation (juice budget — this matters as much as the rules):**
  - Card deal-in: staggered arc tween with slight rotation.
  - Card flip: squash-and-stretch scale tween.
  - Move-to-foundation: bezier arc + gold particle burst on landing.
  - Stack-complete: screen-shake (subtle), spark shower, XP counter pop.
  - Win cascade: full k-card physics cascade with chiptune fanfare.
  - Relic pickup: slot-machine style 3-card reveal, chosen relic flies to HUD.
  - Menu: animated pixel bats/title shimmer. Idle animations on the title screen.
- **Sound:** chiptune-style SFX generated procedurally (square/triangle wave bleeps for
  flip/move/win, noise burst for shuffle). A simple looping chip melody per mode. All audio
  generated by the asset pipeline (below) — no licensed assets. Mute toggle persists.

### 2.3 Asset pipeline (code-generated, licensing-clean)

All art + audio are generated by Python scripts in `tools/` and committed as PNG/WAV:
- `tools/gen_cards.py` — renders the 52-card deck + backs + relic icons with PIL in the
  palette (deterministic, seeded).
- `tools/gen_sfx.py` — synthesises WAV SFX (sine/square/noise envelopes) and the loop music.
- Rerunning the generators reproduces assets byte-for-byte. **No third-party art or audio
  enters the repo** — every pixel is ours, which is part of the brand.

## 3. Platforms

| Phase | Targets | Notes |
|---|---|---|
| v1 (this build) | Windows, macOS, Linux desktop | Godot 4.x exports; keyboard + mouse |
| v2 | Android, iOS | Touch-first UI layer; architecture must keep game logic input-agnostic from day 1 |
| later | Web (WASM) | Only if Godot export size is acceptable |

**Architecture requirement (enforced in v1):** game logic (rules engine, scoring, relic
system) lives in pure-GDScript classes with zero scene/input dependencies, so a touch layer
can replace input handling without touching rules. Keyboard shortcuts (space = draw, U = undo,
H = hint) plus full mouse interaction.

## 4. Tech stack

- **Godot 4.7.x** (GDScript, no C# — keeps exports simple and mobile-v2 cheap).
- Project layout: `project.godot` at repo root; `scenes/`, `scripts/`, `assets/`,
  `tools/`, `docs/`.
- Git repo: `~/Projects/respect-gaming/solitaire` (this repo). MIT licence.
- Save files: `user://saves/` JSON, versioned with a `save_version` int.
- Settings: display scale, draw mode, mute, fullscreen — persisted locally.

## 5. Gates (every commit must pass)

1. `tools/venv/bin/gdparse` — every `.gd` file parses (syntax gate).
2. `gdlint` — style pass, zero errors (warnings tolerated).
3. `godot --headless --import` — project imports with **zero script errors** (exit 0).
4. `godot --headless --script tests/smoke.gd` — rules-engine unit smoke: builds a deck,
   plays a scripted legal move sequence, asserts foundation win detection, asserts relic
   modifier application. Must exit 0.
5. **Privacy gate:** `grep -rE "HTTPRequest|HTTPRequestNode|WebSocketPeer|StreamPeerTCP|json.*http"` over `scripts/` returns nothing. No network code ships.
6. Git history: conventional commits (`feat:`, `fix:`, `art:`, `sfx:`), one logical change per commit.

Toolchain paths on the build box:
- Godot: `~/Projects/hermes/home/bin/godot` (4.7.2-stable)
- gdtoolkit venv: `~/Projects/respect-gaming/.tools-venv/` (`gdparse`, `gdlint`)

## 6. v1 acceptance criteria (binary)

- **A1** — `godot --headless --import` exits 0 with no script errors.
- **A2** — Classic mode fully playable: legal-move enforcement, draw 1/3, undo, hint,
  win detection, cascade animation. Verified by smoke test + code review.
- **A3** — Roguelike mode playable: ≥8 relics implemented from §2.1, ≥4 floor rules,
  run/score persistence, relic-choice UI with 3-card reveal animation.
- **A4** — All juice items from §2.2 animation list implemented.
- **A5** — Procedural asset pipeline runs; deck sprites + SFX + loop music exist in repo
  and are byte-reproducible.
- **A6** — All 6 gates from §5 pass.
- **A7** — Zero network-call code paths (gate 5) and no third-party binary assets.
- **A8** — Menu contains "Support us" (Patreon URL placeholder) exactly once, unobtrusive.
- **A9** — Repo history shows conventional commits; final commit verified on `main`.

## 7. Out of scope for v1

- Mobile builds (v2 — but input-agnostic architecture is in scope).
- Multiplayer, accounts, cloud saves (violates the charter anyway).
- Statutory Solitaire variants (Spider, Freecell) — post-v1 content roadmap.
- Steam packaging / store submission.
- Real Patreon URL (placeholder `https://www.patreon.com/respectgaming` until launched).

## 8. Roadmap after v1

1. Mobile exports + touch layer (v2).
2. Spider + Freecell as mode expansions.
3. More relics/floor rules, seasonal events **without** FOMO mechanics (events persist
   forever once released — no "you missed it").
4. **v1.1 — H3-Image menu/key art pass** (operator-side, local ComfyUI): title background,
   mode-select splash, relic-pickup vignette, Patreon/itch key art. Diffusion renders are
   pixel-quantised (downscale + snap to the purple/crimson/gold palette) to sit in the
   8-bit look. In-game card/table/UI sprites STAY procedural (PIL) — diffusion can't hold
   the frame-consistency a 52-card deck needs, and A5 reproducibility applies to sprites
   only. Charter note: locally generated = no third-party assets, so A7's asset rule holds;
   assets ship as committed PNGs rather than script-regenerable output. Once a look is
   approved, its prompt is reused VERBATIM for all remaining pieces (style consistency).
5. Brand site + Patreon launch.
6. Steam page (free game with optional supporter DLC? — decide with care; never gate).
