# Leveling Up: short design

**Date:** 2026-12-12
**Status:** approved 2026-12-12 (owner: "It looks good")

## Intent

Leveling Up is a prestige system that gives the player a long-term goal. Once lifetime XP
reaches 10M, the player can Level Up. Leveling Up wipes their progress in exchange for a
permanent bonus to all gold and XP gains: +1% for every full 10M XP they have at that moment.

## Decided

- **Owner:**
  - Leveling Up becomes available at 10M XP.
  - The bonus is +1% to gold and XP gains per full 10M XP at the time of Leveling Up. For
    example, 47M XP gives +4%.
  - Leveling Up wipes gold, XP, upgrades, Enhancements and boss kills. XP has to go too, or the
    same XP could be cashed in again.
  - Each Level Up's bonus adds to the total: +4% and then +3% makes +7%.
  - The goal is always in view (approach B, below).
- **My calls, approved together with the design:**
  - **Saved state:** a new `level` (times leveled up) and `levelBonus` (total bonus, e.g. 0.07).
    Old saves load with 0 and 0. Invalid values are repaired to 0.
  - **Where it applies:** `earn()` multiplies by `(1 + levelBonus)` and by the Rallying Cry
    multiplier. This covers clicks, Raiders, kill bonuses and offline credit, since the bonus is
    permanent. Damage is unchanged.
  - **Display:**
    - The "+X/sec" figure includes the bonus.
    - The XP line, above the stage on the right, changes with progress:
      - Before 10M XP, as level 0: `3.2M / 10M XP`
      - With a level: `47.1M XP`, with `Level 2 (+7%)` on its own line below it (changed
        2026-12-12 at the owner's request: one combined line ran into the gold text)
    - At 10M XP or more, a `Level Up +4%` button appears next to Reset. Its tooltip says what
      will be wiped and when the next +1% comes (the next multiple of 10M).
  - **Confirmation:** a Yes/No popup, like Reset's: "Level Up for a permanent +4% gold and XP?
    Gold, XP, upgrades, Enhancements and kills will be reset."
  - **Also clears:** an active Rallying Cry and the "while you were away" message, the same as
    Reset does.
  - **Reset** (the existing button and `/iw reset`) wipes everything, levels and bonus included.
  - **Slash command:** `/iw levelup` opens the same confirmation (only once it's available).
  - **Tuning:** the 10M threshold and the 1% step live in `Config.lua`.

## Approaches

- **A. Hidden until ready:** nothing shows until 10M XP. It's the simplest, but players can't
  see the goal.
- **B. Goal always in view (picked):** the XP line shows progress toward 10M, then the level and
  bonus, and the button appears at 10M. It costs one line of text and makes the long-term goal
  visible.
- **C. A separate Levels panel:** too much room for two numbers right now.

## Non-goals

- Spending levels on anything (talents, a shop), and level-gated content.
- Changing damage, boss HP or upgrade costs.
- Partial credit: 19.9M XP gives +1%, not +1.99%.
