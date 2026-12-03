# Profession Leveling Companion

**An in-game viewer for the profession leveling guides from [WoW-Professions.com](https://www.wow-professions.com).**

Stop alt-tabbing to a browser while you level a profession. Open your profession window and the matching guide opens beside it, already scrolled to the skill range you are in.

> **All guide data shown by this addon comes from [WoW-Professions.com](https://www.wow-professions.com) and belongs to that site and its author.** This addon is only a conduit to that information. Its author did not create the guides and claims no ownership of or credit for them. The addon is unofficial and not affiliated with WoW-Professions.com. For the full guides, with explanations, maps, routes and alternatives, please visit and support the site.

## Features

- **Follows your skill.** Shows your current skill, greys out the ranges you have passed, marks the one you are in and scrolls to it. Updates as you level.
- **Opens with your profession window.** Shows the right guide when you open a profession and closes with it. A small "Guide" button is added to the profession window. Turn the automatic opening off with `/wowprof auto`.
- **Shopping list with what you own.** Every material with the quantity needed and how many you already have, bank included.
- **Crafts per skill range.** What to make, how many, and the materials for each step. Hover any line for the item or spell tooltip.
- **Where to get recipes.** Lines for the plans, patterns, formulas and schematics a guide needs, saying which vendor, drop or reputation they come from.
- **Waypoints.** Click a recipe line to set a waypoint to its vendor, trainer or quest giver, where a location is known. Uses TomTom if installed, otherwise the built-in map pin where the game has one.
- **Wowhead links.** Right-click any line to get its Wowhead page for your game version, ready to copy.
- **Link to the full guide.** Every guide has a copyable link to the original on WoW-Professions.com.
- **Minimap button.** Click to open, drag to move, `/wowprof minimap` to hide.

## Game versions

One addon for every version. It detects the client and shows only the guides for it:

- Retail (Midnight), with guides for every expansion from Classic to Midnight
- Mists of Pandaria Classic
- Cataclysm Classic
- Wrath of the Lich King Classic and Titan Reforged
- Burning Crusade Classic (Anniversary)
- Classic Era, Hardcore and Season of Discovery
- WoW Forever

## Optional addons

Neither is required. The addon works without them.

- **[TomTom](https://www.curseforge.com/wow/addons/tomtom)** for waypoint arrows.
- **QuestieDB** (installed with current Questie on Classic versions) to find vendor locations for recipes the site does not link to an NPC. Nothing from Questie is bundled; the lookup happens in game, and only if you have it.

## Commands

- `/wowprof` opens or closes the guide (also `/wprof`)
- `/wowprof auto` turns opening with the profession window on or off
- `/wowprof minimap` shows or hides the minimap button
- `/wowprof about` shows the detected game version, data date and credits
- `/wowprof help` lists the commands

## Good to know

- **The guide data is a snapshot.** Addons cannot reach the internet from inside the game. The data is refreshed from the site automatically and ships with each addon update, so keep the addon updated. The window shows the date the data last changed.
- **Gathering guides are brief.** Mining, Herbalism, Skinning and Fishing guides are mostly routes and maps, which only the website can show. The addon lists their skill ranges and links to the full guide.
- **Waypoint coverage varies.** Locations come from the site's NPC pages, which today exist for Classic Era, Burning Crusade Classic and WoW Forever. Other Classic versions get vendor locations through QuestieDB if you have it. Retail has no waypoints yet.
- **Retail skill tracking needs one visit.** Retail tracks skill per expansion and only reports it while the profession window is open, so open each profession once. It is remembered per character after that.
- **English clients work best.** On Classic Era, Burning Crusade, Wrath and Forever the profession is matched by name, so skill following may not work in other languages. Guide text is in English everywhere; item and spell names use your client's language.

## Credits

- Guide data: [WoW-Professions.com](https://www.wow-professions.com). All of it is theirs.
- Optional vendor locations: the QuestieDB addon, queried in game.
- Wowhead links point to [Wowhead](https://www.wowhead.com); nothing is taken from it.
