# Profession Leveling Companion (addon)

An in-game viewer for the profession leveling guides published on
**[WoW-Professions.com](https://www.wow-professions.com)**.

## Attribution - please read

**All guide data shown by this addon comes from
[WoW-Professions.com](https://www.wow-professions.com) and belongs to that site
and its author.** This addon is only a conduit to that information. Its author
did not create, and claims no ownership of or credit for, any of the guide data.

- The addon is unofficial and is not affiliated with or endorsed by WoW-Professions.com.
- It bundles only the structured facts of each leveling guide (item/spell IDs,
  quantities, skill ranges), plus the site's short lines saying where a needed
  recipe (Plans, Pattern, Formula, Schematic ...) comes from - those lines are
  quoted from the site, up to 220 characters each. The explanations, maps,
  routes, trainer locations and alternatives are **not** copied - every guide
  shows a link to the full original on the site, which is where you should go
  for the real thing.
- The credit line is shown permanently in the addon window, in the `.toc`,
  in `/wowprof about`, and at the top of every generated data file.
- If you intend to publish this addon (CurseForge, Wago, GitHub ...), ask
  WoW-Professions.com for permission first. Attribution is not the same as
  permission, and the site's content is copyrighted.

## What it does

- Click the book icon on the minimap to open the window (drag it to move it
  around the minimap; `/wowprof minimap` hides or shows it). `/wowprof`,
  `/wprof` and the addon-compartment button on retail do the same.
- **It follows your skill.** The guide shows your current skill, greys out the
  ranges you have passed, marks the one you are in ("you are here") and scrolls
  to it. It updates as your skill goes up. On retail, skill is tracked per
  expansion and can only be read while the profession window is open, so open
  each profession once; it is remembered per character after that.
- **It opens with the profession window.** Opening a profession shows that
  profession's guide (on retail, for the expansion the window is showing) and
  closes it again with the window. `/wowprof auto` turns this off or on. The
  profession window also gets a small "Guide" button.
- Pick a profession: shopping list (with how many you already own, bank
  included) and the crafts per skill range. Hover a line for the item/spell tooltip.
- Blue "Recipe:" lines say where to get a recipe the guide needs (vendor,
  drop, reputation ...), under the skill range that needs it or in a
  "Recipes to get" block at the top.
- When the site links the vendor, trainer or quest giver on such a line, the
  line ends in "[click for waypoint]". Clicking it sets a
  [TomTom](https://www.curseforge.com/wow/addons/tomtom) waypoint (one per NPC
  when there is an Alliance and a Horde one). Without TomTom it sets the
  built-in map pin where the client has one, otherwise it prints the
  coordinates. The coordinates come from the site's NPC pages. Currently the
  site only links NPCs in its Classic Era, Burning Crusade Classic and WoW
  Forever guides, so only those have waypoints.
- **Optional: QuestieDB.** For recipe lines the site does not link to an NPC,
  the addon asks the [QuestieDB](https://github.com/Questie/QuestieDB) addon -
  if you have it installed (it comes with current Questie on the Classic
  clients) - which vendors sell that recipe item and where they stand, and
  offers the same click-for-waypoint. Vendors for the other faction are left
  out, and at most five are offered. Nothing from Questie is bundled or copied
  into this addon: the lookup happens in game through QuestieDB's public API,
  the tooltip says when a location came from it, and without QuestieDB those
  lines simply have no waypoint. QuestieDB does not exist for retail.
- Right-click any item or recipe line to put its Wowhead page (for your game
  version) in the link box at the bottom, selected and ready for Ctrl+C. The
  game cannot open a browser, so copy-and-paste is as far as an addon can go.
  The link is built from the item/spell ID; nothing is fetched from Wowhead.
- Tooltips use the addon's own tooltip frame, so hovering a line does not pop
  up the "currently equipped" item comparison.
- The link to the full guide sits in a box at the bottom - click it and press Ctrl+C.
- `/wowprof about` prints the detected game version, data date and credits;
  `/wowprof help` lists the commands.

### Correct game version

`Flavor.lua` reads the client's interface version at load and keeps only the
matching data set:

| Client                          | Interface    | Data file          |
| ------------------------------- | ------------ | ------------------ |
| Retail (Midnight)               | 60000+       | `Data/Retail.lua`  |
| Mists of Pandaria Classic       | 5xxxx        | `Data/Mists.lua`   |
| Cataclysm Classic               | 4xxxx        | `Data/Cata.lua`    |
| Wrath Classic / Titan Reforged  | 3xxxx        | `Data/Wrath.lua`   |
| Burning Crusade Classic         | 2xxxx        | `Data/TBC.lua`     |
| WoW Forever                     | 16000-19999  | `Data/Forever.lua` |
| Classic Era / Hardcore / SoD    | below 16000  | `Data/Vanilla.lua` |

On retail every expansion's guides are included; the window opens on the
expansion the server is currently on and the `<` `>` buttons switch between them.

## Install

Copy (or link) the `WoWProfessions` folder into the `Interface\AddOns` folder
of each game version you play, e.g.
`World of Warcraft\_retail_\Interface\AddOns\WoWProfessions`.

## Keeping the data up to date

Addons cannot access the internet from inside the game, so the data is a
snapshot that you refresh by running the updater (Python 3.9+, no extra packages):

```powershell
python tools/update_data.py
```

It reads the site's sitemap (so new guides are picked up automatically),
re-downloads the leveling guides, regenerates `WoWProfessions/Data/*.lua`, and
refreshes the `## Interface:` line in the `.toc` with the current client
versions (from warcraft.wiki.gg). Then `/reload` in game, or re-copy the folder
if you did not link it.

A data file is rewritten only when its guide data really changed, so the date
shown in the addon ("Data last changed") is the date of the last real change,
not of the last check.

Options: `--only retail|mists|cata|wrath|tbc|forever|vanilla`, `--force`
(ignore the page cache in `tools/.cache`), `--delay SECONDS` (pause between
requests, default 0.5 - please be gentle with the site), `--allow-shrink`
(see below).

### Daily automatic update (GitHub Actions)

`.github/workflows/update-data.yml` runs the updater every day at 06:17 UTC
and commits to the default branch only when something changed. It can also be
started by hand from the repository's **Actions** tab ("Run workflow").

Two safety nets keep an unattended run from damaging the data:

- If any page fails to download, nothing is written and the run fails.
- If a data file would lose more than 30% of its entries (the usual sign that
  the site's layout changed and the parser needs attention), that file is
  left alone and the run fails. Tick `allow_shrink` on a manual run, or pass
  `--allow-shrink` locally, if the drop is genuine.

A failed run shows up as a red X in the Actions tab and GitHub emails the
repository owner. Note that GitHub pauses scheduled workflows in a repository
with no activity for 60 days; the Actions tab shows a button to re-enable it.

When the data changed and the project has a version tag, the workflow also
tags a data release (`v1.0.0-data.20261203`) and runs
`.github/workflows/release.yml`, which packages the addon and uploads it to
CurseForge and GitHub Releases. Pushing a version tag yourself (`v1.1.0`) does
the same. Setup steps are in [curseforge/LISTING.md](curseforge/LISTING.md).

If you run the addon straight from this repository instead, pull it and re-copy
the `WoWProfessions` folder (unless it is linked). The version then shows as
`@project-version@`, which the packager replaces in released zips.

The updater follows the site's `robots.txt`, identifies itself honestly, and
revalidates cached pages instead of re-downloading unchanged ones.

### When the site changes

The page patterns live in the `RULES` table at the top of
`tools/update_data.py` (one line per expansion/game version). A new expansion
or a renamed URL scheme means adding or editing a line there. The run log
prints `mats / ranges / steps` per guide, so a guide that suddenly parses to
zero is easy to spot.

## Known limits

- Gathering guides (Mining, Herbalism, Skinning, Fishing) are mostly routes
  and maps; the addon shows their skill brackets and sends you to the site.
- A few guides with unusual layouts parse only partly. The link to the full
  guide is always there.
