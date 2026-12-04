# Holyshit

A World of Warcraft (Classic) addon with personal healing quality-of-life customizations. New features are added over time.

## Features

While you are in a party inside a dungeon (not in raids or the open world):

- **Under attack call-out**: when you take damage, yells "Help! I'm under attack!" and plays the Help emote. Fall damage is ignored. Only damage triggers it (not pulling aggro), and it is silenced for 1 minute so repeated attacks do not spam.
- **Out of mana warning**: when your mana drops below what your Heal spell costs (highest known rank), says "I'm out of Mojo!" in party chat. Also plays the Out of Mana emote. Silenced for 1 minute.

While grouped (any instance or the open world):

- **Mob count on unit frames**: a skull icon with a number on the top right of your frame and each party/raid member's frame shows how many hostile mobs are currently targeting them. Hidden at 0. Works with the default Blizzard party frames and raid-style frames. Only mobs with a visible enemy nameplate are counted, so keep enemy nameplates on (default key `V`).

## Usage

- `/holyshit` shows the cooldown and the detected Heal cost.
- `/holyshit debug` shows how many nameplates were seen, unreadable (secret), and counted for the mob count.
- `/flee` yells the "under attack" call right away (ignores the cooldown).
- `/oom` says the "out of Mojo" message right away in party chat, or say if you are not grouped.

## Installation

Copy this folder to `World of Warcraft/_classic_/Interface/AddOns/Holyshit` (the folder name must be `Holyshit`).
