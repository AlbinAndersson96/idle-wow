# Rallying Cry: short design

**Date:** 2026-12-12
**Status:** approved 2026-12-12 (owner: "Go ahead")

## Intent

About once a minute, a glowing Rallying Cry of the Dragonslayer icon (file ID 134153) appears
at a random spot on the boss stage for 5 seconds. Clicking it doubles all gold income for
10 seconds. It's a short, rewarding thing to watch for while you idle.

## Decided

- **Owner:**
  - It appears about once per minute on average.
  - It disappears after 5 seconds.
  - Clicking it doubles all gold income for 10 seconds.
  - The icon is 134153.
- **My calls, approved together with the design:**
  - **Timing:**
    - Each appearance comes a random 30–90 s after the previous one, counting only while the
      window is open.
  - **Look:**
    - A 48 px icon with a pulsing additive gold glow, placed fully inside the stage and drawn
      above the boss model.
    - It fades in, then fades out over its last second.
    - Clicking it is not a boss hit.
  - **What doubles:**
    - All gold income doubles: clicks, Raiders and kill bonuses.
    - XP grows by the same doubled amount, since XP is lifetime gold.
    - Damage is unchanged.
  - **Catching another while active** resets the timer to 10 s. It doesn't stack.
  - **While active:**
    - A gold "Rallying Cry x2 gold (Ns)" line appears beside the gold.
    - The "+X/sec" figure shows the doubled rate.
  - **Not saved:** a reload or logout ends the effect, and offline credit is never doubled.
  - **Tuning:** every number lives in `Config.lua`.

## Non-goals

- Other kinds of random pop-ups or effects.
- Sound.
