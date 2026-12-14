# Retro Games

Klasszikus telefonos játékmechanikák Androidra, saját grafikával (Godot 4.8).

## APK építése

```
scripts/build_apk.sh
```

Kimenet: `build/retro-games.apk` (debug, arm64). Az első futás letölti a Godot-ot, az export template-eket és az Android SDK-t (~1,5 GB).

## Tesztek

```
/opt/godot/godot --headless --fixed-fps 60 --path . -s res://tests/run_tests.gd
```

## Felépítés

- `scripts/core/` – közös alap (autoloadok): `Save` (JSON-mentés), `Actions` (bemeneti akciók), `Audio` (hang és zene; a hangokat a `Synth` generálja, a dallamok a `music.gd`-ben), `Router` (jelenetváltás, Android vissza gomb); `games.gd` a játéklista.
- `scripts/ui/touch_controls.gd` – képernyős D-pad és A/B gombok, többujjas érintéssel.
- `scenes/menu.tscn` – főmenü.
- `scripts/chain/` – golyólövő: `chain_model.gd` (lánclogika, rajzolás nélkül), `chain_levels.gd` (pályák), `chain_game.gd` (jelenet).
- `scripts/ball/` – labdás platformer: `ball_levels.gd` (pályák szöveges rácsként, jelmagyarázattal), `ball_player.gd` (labda, 3 forma), `ball_game.gd` (jelenet).
- `scripts/cave/` – rácsos puzzle: `cave_model.gd` (kövek, ellenfelek, kulcsok, ellenőrzőpont; rajzolás nélkül, jelmagyarázattal), `cave_levels.gd` (pályák és ellenőrzött megoldásaik), `cave_game.gd` (jelenet), `cave_editor.gd` (pályaszerkesztő, 3 mentési hely).
- `scripts/ui/game_panel.gd` – közös menüpanel a játékokhoz.
- `scripts/ui/style.gd` – közös kinézet (színek, betű, téma); `scripts/ui/gfx.gd` – kódból generált textúrák (árnyalt gömb, fényudvar, kőcsempe, drágakő). `scripts/ui/particles.gd` – egyszerű részecskerendszer (por, szilánk, csillanás, felúszó felirat). `scripts/ui/backdrop.gd` – shaderes háttér külön viewportban (álló háttér egyszer számolódik, mozgó fél felbontásban: kíméli a telefon GPU-ját).
- `shaders/` – hátterek: főmenü (`synthwave`), golyólánc (`stone_floor`), labda kaland (`sky`), kincsbarlang (`cave_rock`).
- `assets/fonts/` – Baloo 2 betűtípus (SIL Open Font License, `OFL.txt`).
- `tests/balance_bot.gd` – automata játékos a pályák hangolásához (`CD=0.6` = lövésköz másodpercben).
