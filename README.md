# Holyshit

A World of Warcraft (Classic) addon with personal healing quality-of-life customizations. New features are added over time.

## Features

While you are in a party inside a dungeon (not in raids or the open world):

- **Under attack call-out**: on the second hit within 5 seconds, yells "Help! I'm under attack!" and plays the Help emote. Fall damage is ignored. This is an experiment: set `YELL_ON_HIT = 1` in `Holyshit.lua` to go back to the first hit. Only damage triggers it (not pulling aggro), and it is silenced for 1 minute so repeated attacks do not spam.
- **Under attack alert**: while a mob has aggro on you, the screen edges glow red and a big blinking "UNDER ATTACK!" shows so you notice it while watching the tank. Casting Fade calms it (dim glow, small orange text) for 10 seconds; losing aggro removes it.
- **Out of mana warning**: when your mana drops below what your Heal spell costs (highest known rank), says "I'm out of Mojo!" in party chat. Also plays the Out of Mana emote. Silenced for 1 minute.
- **Shadow Word: Death safety mark**: Shadow Word: Death hurts you for the damage it deals, so it is only safe when it kills your target. Otherwise a big red `X` is drawn over the spell's action bar button (nothing is shown when it is safe). Uses the spell's minimum damage from its description (spell power included). Works on the default action bars, anywhere (not just dungeons).

## Usage

- `/holyshit` shows the cooldown and the detected Heal cost.
- `/flee` yells the "under attack" call right away (ignores the cooldown).
- `/oom` says the "out of Mojo" message right away in party chat, or say if you are not grouped.

## Installation

Copy this folder to `World of Warcraft/_classic_/Interface/AddOns/Holyshit` (the folder name must be `Holyshit`).
