# More Upgrades — design

## Why

Three Upgrades run out too early. More of them give a run more steps to buy before Level Up,
and two new effect types add variety: Squire makes Gear (and crits) matter for idle damage,
and Loot Council is the first Upgrade that grows gold rather than damage.

## Goals

- Five higher-tier Upgrades on the existing formula (data entries, existing effect types).
- **Squire**: steady damage per second that scales with click damage, crits averaged in.
- **Loot Council**: a bigger gold bonus on each kill.
- Squire damage shows as its own grouped floater, in a different color from Raider damage.

## Non-goals

- No new Enhancements for the new Upgrades (can come later as data).
- No individual Squire "clicks" or crit floaters (approach A, rejected below).
- No changes to Level Up, Rallying Cry, bosses or save format.

## Approaches (Squire)

- **A. Real clicks**: Core fires `Game.Click` on a timer per Squire; offline uses an average.
  Looks like clicking, with crit pops, but two code paths must agree and many Squires flood
  the stage.
- **B. Steady damage in `Game.Advance`** — *chosen*. One path for live and offline time,
  fits the existing loop and tests. Cost: Squire crits are never visible individually.

## The Upgrades

Display order is data order. Costs and numbers are starting values, to be tuned by playing.

| id | Name | Effect (per copy) | Unlock | baseCost | growth | currentStat |
|---|---|---|---|---|---|---|
| gear | Gear | +1 click | — | 15 | 1.15 | clickDamage |
| raider | Raider | +1 dps | gear 10 | 50 | 1.15 | raiderDps |
| buff | Buff | x1.10 all damage | raider 10 | 500 | 1.5 | multiplier |
| **squire** | Squire | +0.5 clicks/s | gear 25 | 1,000 | 1.15 | squireDps |
| **lootcouncil** | Loot Council | +5% of max HP kill bonus | raider 25 | 5,000 | 1.2 | killBonus |
| **tierset** | Tier Set | +25 click | buff 10 | 20,000 | 1.15 | clickDamage |
| **raidgroup** | Raid Group | +40 dps | tierset 10 | 100,000 | 1.15 | raiderDps |
| **worldbuff** | World Buff | x1.25 all damage | raidgroup 10 | 1,000,000 | 1.5 | multiplier |
| **legendary** | Legendary | +500 click | worldbuff 5 | 5,000,000 | 1.15 | clickDamage |
| **guild** | Guild | +1000 dps | legendary 10 | 25,000,000 | 1.15 | raiderDps |

Icons: WoW Classic icon paths fitting each name, picked by the builder.

## New effect types

- `squireClicks = n` (Upgrades): n automatic clicks per second per copy.
  `Game.SquireDps(state) = sumEffect("squireClicks") * Game.ClickDamage(state) * critFactor`,
  where `critFactor = 1 + CritChance * (CritDamage - 1)` when both are > 0, else 1.
  Click damage already includes the all-damage multiplier, so Squire is not multiplied again.
- `killBonus = f` (Upgrades): adds f to `Config.killBonusFraction` per copy.
  `Game.KillBonusFraction(state)` replaces the direct Config read in `dealDamage`. The bonus
  still goes through `earn()`, so the Level Up bonus and Rallying Cry scale it as before.
  It never affects damage.
- Enhancements' `parentEffectMult` / `parentEffectAdd` work on both keys automatically.
- New `currentStat` values: `squireDps` ("now 12/s") and `killBonus` ("now 35%", the total
  kill bonus fraction including the base 25%).

## Game.Advance and floaters

- `Advance` uses `RaiderDps + SquireDps` as its damage rate. Its result gains `squireDealt`:
  the Squire share of `dealt`, split in proportion to the two rates.
- Core passes `r.dealt - r.squireDealt` to `UI.AddRaiderDamage` and `r.squireDealt` to a new
  `UI.AddSquireDamage`. The UI groups Squire damage into one small floater per
  `raiderFloaterInterval`, colored light blue (about 0.4, 0.75, 1), separate from the grey
  Raider floater.
- Offline credit is unchanged apart from Squire damage now counting toward it.

## Save, Reset, Level Up

No new saved fields: new Upgrades live in `state.owned` like the others, which Reset and
Level Up already wipe.

## Calls made (builder's to adjust)

- Unlock counts: 10 of the previous tier, but 5 after World Buff (its 1.5 growth makes 10
  copies very expensive). Squire unlocks off Gear and Loot Council off Raider, at 25.
- Raid Leader keeps doubling only Raider, not Raid Group or Guild (Enhancements are per
  parent).
- Tests: new effect math and `Advance` split in `test_game.lua`, new entries in
  `test_data.lua`, the Squire floater in `test_smoke.lua`.
