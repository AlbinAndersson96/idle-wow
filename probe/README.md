# IdleWoW Probe

A standalone test addon that checks WoW Forever supports what the IdleWoW game needs: drawing,
input, timing, saving and 3D boss models. It shares no code, globals, slash commands or saved data
with the real `IdleWoW` addon.

## Install

Copy the `IdleWoW_Probe` folder into the Forever client's `Interface/AddOns` folder.
The `.toc` targets WoW Forever (Interface 16001).

## Commands

- `/iwp` toggles the window
- `/iwp info` prints the client build and checks for each drawing API
- `/iwp stress <n>` sets how many bouncing sprites the stress test draws
- `/iwp models` opens the 3D boss model test
- `/iwp reset` clears the saved data

## Test checklist

| # | Check | Expected |
|---|-------|----------|
| 1 | Log in | Chat shows "first run", or the gold earned while offline |
| 2 | `/iwp info` | Every API line says **yes** |
| 3 | Click the coin | It squashes, "+1" floats up from the cursor and fades out |
| 4 | Watch the right panel | Tiles scroll, the ember sprite animates, icons orbit and spin, the blue line follows them, the green box is cut off at the panel edges |
| 5 | Stress button (200 / 1000 / 3000) | Note the FPS and the OnUpdate ms at each step |
| 6 | Close with Escape, wait, reopen | Gold kept rising while the window was hidden (1/sec) |
| 7 | Log out, wait a few minutes, log in | Chat reports gold earned offline |
| 8 | Click the coin now and then for 5+ minutes without moving | Chat says whether the AFK flag turned on even though you were clicking |

### 3D model test (`/iwp models`)

| # | Check | Expected |
|---|-------|----------|
| 9 | Open the window, step through bosses with Prev/Next | Each Classic boss appears as a 3D model; the status line says "model loaded" |
| 10 | Click the boss | It plays a hit animation, the panel shakes, HP drops; at 0 HP it plays its death animation |
| 11 | Drag the boss / use the mouse wheel | It rotates / zooms |
| 12 | Anim buttons (Stand, Hit, Attack, Spell, Death) | Each plays, or the model ignores ones it doesn't have |
| 13 | Click **Test all**, wait ~30s, then `/reload` | Results are saved to `IdleWoWProbeDB.models` |

Regenerate the textures with `python3 probe/make_textures.py probe/IdleWoW_Probe/media`.
