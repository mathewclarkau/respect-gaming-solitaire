# Architecture

Respect Solitaire is a Godot 4.7 GDScript project with one hard architectural rule:

> **`scripts/core/**` is pure logic. `scripts/view/**` owns the scene tree.**

The engine never knows the view exists. Every rule, every relic, every floor rule and the
entire run state machine live in `core/` and can be exercised headlessly. That keeps the
rules input-agnostic (SPEC §3: a touch layer can be added without touching rules) and makes
the smoke test scene-free.

## Layers

```
scenes/main.tscn          root node "App" -> scripts/app.gd (the only scene file)
scripts/app.gd            class_name App     build node tree, settings, screen switching, global keys
scripts/core/             pure logic — RefCounted, Array, Dictionary, String, JSON, FileAccess,
                          DirAccess, RandomNumberGenerator. NO Node, scene, input, Tween,
                          CPUParticles or DisplayServer references anywhere.
  card.gd                 Card      one card: suit, rank, face_up, id (= suit * 13 + rank - 1)
  deck.gd                 Deck      build_52(), with_seed(seed)
  modifiers.gd            Modifiers relics + uses + floor rules + counters for ONE deal
  scoring.gd              Scoring   XP constants and multipliers
  rules_engine.gd         RulesEngine  the Klondike state machine: moves, undo, relic hooks
  hint.gd                 HintFinder   hint priority + auto-complete plan
  relics.gd               Relics    10 definitions + choice roll
  floor_rules.gd          FloorRules 5 definitions + escalation roll + N values
  run_state.gd            RunState  run phase / floor / xp / relics / rules
  persist.gd              Persist  versioned JSON in user://saves/runs.json
  settings.gd             Settings scale, draw mode, mute, fullscreen
scripts/view/             everything that touches the scene tree
  layout.gd               Layout       pixel constants, position_for(loc), hit rects
  card_textures.gd        CardTextures cached load() of generated PNGs
  pixel_label.gd          PixelLabel   draws the generated 5x7 font
  pixel_button.gd         PixelButton  TextureButton + centered PixelLabel
  tween_kit.gd            TweenKit     static arc / flip / pop / shake helpers
  card_view.gd            CardView     Node2D with face + back sprites
  card_layer.gd           CardLayer    input, deal-in, sync-to-engine animation
  fx.gd                   FxLayer      gold burst, spark shower, floating XP, flash
  cascade.gd              Cascade      win cascade physics with trails
  audio.gd                GameAudio    SFX pool + looping music
  table_screen.gd         TableScreen  game screen controller, event -> FX dispatch
  hud.gd                  Hud          score/XP line, rule chips, relic icons, buttons, timer
  relic_choice.gd         RelicChoice  slot-machine relic reveal overlay
  overlay.gd              Overlay      pause / settings / confirm / intros / pickers / toasts
  menu.gd                 MenuScreen   title shimmer, bats, idle cards, buttons, "Support us"
assets/ui/title_shimmer.gdshader      canvas_item shimmer band for the title
```

## Data flow

```
input (TableScreen)  ->  CardLayer detects gesture  ->  RulesEngine.play(move)
                                                             |
                                                     MoveResult (Dictionary)
                                                             v
                                   TableScreen._on_move -> CardLayer.sync + FxLayer + GameAudio
                                                        -> _after_move -> Hud.update / win / loss
```

A `MoveResult` is the only thing that leaves the engine:

```gdscript
{
    "kind": "move" | "draw" | "redeal" | "undo" | "relic",
    "move": <the move dict that was accepted, or {}>,
    "moved": Array[Card],    # physically moved cards, source order
    "flipped": Array[Card],  # auto-flipped face-up after the move
    "hidden": Array[Card],   # undo only: cards turned back face-down
    "fogged": Array[Card],   # relocated by the Fog floor rule
    "xp_delta": int,
    "xp_text": String,       # e.g. "+10", "+5 FLIP", "-5 VAMPIRE"
    "events": Array[String]  # draw/redeal/flip/foundation/stack_complete/win/vampire_drain/
                             # fog/seance/cursed_empty/ace_power/rat_power/grave/mirror/...
}
```

Move dicts accepted by `play()` and returned by `all_legal_moves()`:

```
{"kind":"tableau_to_tableau","from_col":c,"from_index":i,"to_col":t}
{"kind":"waste_to_tableau","to_col":t}
{"kind":"tableau_to_foundation","from_col":c,"to_pile":p}
{"kind":"waste_to_foundation","to_pile":p}
{"kind":"foundation_to_tableau","from_pile":p,"to_col":t}
{"kind":"draw"}
```

`play()` returns `{}` for an illegal or no-op move — callers treat that as "error sfx".

Undo works on snapshots: `_snapshot()` stores the card-id lists of tableau / foundations /
stock / waste plus the `face_up` map, xp, `redeal_count` and `move_count`. Restoring a
snapshot therefore rewinds everything except relic *uses* (those are deliberately not
refunded) and then applies the undo XP cost.

## Screen shell and the same-tree rule

`App` builds one node tree and never rebuilds it: `Root` (Control) holds `MenuScreen` and
`TableScreen`; both are full-rect Controls and visibility is the only screen switch. Each
of them owns exactly one `Overlay` child, so a modal is always the topmost thing on its
screen. `GameAudio` lives beside `Root` as a plain `Node`.

`TableScreen` owns the world (`Background`, 13 `slot.png` sprites, `CardLayer`, `FxLayer`,
`Cascade`) and the UI over it: the `Hud`, the `Overlay` and the `RelicChoice` overlay. The
two are painted from separate canvas layers. The world stays in the default canvas
(layer 0) under `World`; the UI sits on `UiLayer`, a `CanvasLayer` on layer 1. A canvas
layer paints after every layer below it, so no card, spark or cascade trail can paint over
the HUD or a modal. Card `z_index` only orders cards among themselves. A `CanvasLayer`
does not follow its parent's visibility, so `TableScreen` mirrors its own `visible` onto
the layer. Screen shake moves `World.position` only, so the HUD and modals never wobble.

Opening any modal cancels a drag in flight. `Overlay` and `RelicChoice` each emit `opened`
from the one place they build a modal, `TableScreen` connects both to
`CardLayer.cancel_drag()`, and the cards in hand go back to where the engine has them.

## Input grammar (CardLayer)

* press on the stock rect -> `draw_requested`
* press on a face-up card -> a "drag set" (the tableau run, the waste top or a foundation
  top) follows the mouse; release within 4 px of the press is a click (`card_clicked`,
  which TableScreen turns into a smart move), anything else is a drop.
* drop on a foundation rect with exactly one card -> `*_to_foundation`; drop on a column
  -> `tableau_to_tableau` / `waste_to_tableau` / `foundation_to_tableau`; nothing legal ->
  the cards arc home and `move_rejected` fires (error SFX).
* a modal opening while cards are in hand cancels the drag: the cards go straight back to
  where the engine has them, nothing is played, and no card follows the pointer once the
  modal closes. TableScreen's mouse handler refuses input while any modal is open.
* `mirror_mode` (Mirror Deck) makes the next press on a face-down tableau card emit
  `face_down_clicked` instead of starting a drag.

`RulesEngine.play()` is still the only judge: if it returns `{}` the view simply syncs
back to the engine's truth, so an illegal drag can never desynchronise the table.

## Animation kit

`TweenKit` (static) gives `arc_to` (quadratic bezier), `flip` (squash-and-stretch),
`pop` and `shake`. `CardLayer.sync(result)` is the single reconciliation path: moved
cards arc, flipped/hidden cards flip, fogged cards slide, and every other view that is
out of position tweens home. `CardLayer` sets each view's `z_index` from the engine (stock <
waste < foundation < tableau; 400 for the Séance top, 500 while a card deals in, 1000
while it moves or is dragged) and restores it once a move settles. Those values only order
cards among themselves: the HUD and the modals are on a canvas layer above the whole world.

## Audio

`GameAudio` is a pool of 8 `AudioStreamPlayer`s plus one music player. Every sound name
maps to exactly one committed WAV; the music streams get
`LOOP_FORWARD` with `loop_end` set from their real length so the 4-bar loops are seamless.
Playback is skipped when `DisplayServer.get_name() == "headless"` so headless gate runs
stay silent and leak-free. Muting is a Master-bus mute driven by `Settings`.

## Save shapes (`user://`, versioned)

`user://saves/runs.json` — written through `Persist.save_json`, always carries
`"save_version": 1`. Anything with a different version loads as `{}`.

```json
{
  "save_version": 1,
  "best_run": {"xp": 0, "floor": 0, "date": ""},
  "total_xp": 0,
  "run": { }
}
```

`run` is empty when there is no run in progress, otherwise the `RunState.to_dict()` shape:

```json
{
  "phase": 0, "floor": 2, "xp_run": 1240, "relics": ["bat_wings", "seance"],
  "fanged_ace_used": false, "rules": ["fog", "vampire"], "seed": 12345,
  "draw_mode": 1, "garlic_used": false, "deal_attempt": 0, "deals_won": 1
}
```

Deal state is **never** persisted — resuming a run restarts the current floor's deal.

`user://settings.json` holds `{"save_version":1,"scale":2,"draw_mode":1,"muted":false,"fullscreen":false}`.

## How to add a relic

1. Add the id to `Relics.ALL` and a `{"name","desc"}` entry to `Relics.DEFS` in
   `scripts/core/relics.gd` (UPPER CASE — the 5x7 font has no lowercase).
2. If the relic needs a counter, hang it off `Modifiers` (`uses` covers once-per-deal;
   a dedicated bool covers once-per-run, like `fanged_ace_used` / `garlic_used`).
3. Implement the hook in `scripts/core/rules_engine.gd` and emit a distinct event string.
4. Map the event to FX + SFX in `TableScreen._on_move`.
5. Draw the 24x24 icon in `tools/gen_cards.py` (`relic_icon`), then
   `tools/check_reproducible.sh` to refresh `assets/MANIFEST.txt`.
6. Add a smoke section check in `tests/smoke.gd`.

## How to add a floor rule

1. Add the id + `{"name","desc"}` to `FloorRules.ALL` / `FloorRules.DEFS`.
2. Have `RunState.deal_mods()` translate the rule into a `Modifiers` field.
3. Enforce it inside `RulesEngine` (validation or `play()` post-processing) and emit an event.
4. Map the event to FX + SFX in `TableScreen._on_move`; add a chip in `Hud`.
5. Extend `tests/smoke.gd` `_test_floor_rules`.

## Gates

`gdparse` (syntax), `gdlint` (style, zero warnings), `godot --headless --import`
(0 ERROR lines), `tests/run_smoke.sh` (SMOKE OK), and two privacy greps that must print
nothing. Tabs only, lines ≤ 100 chars, no `class_name` in test scripts.
