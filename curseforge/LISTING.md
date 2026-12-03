# CurseForge project sheet

Everything to fill in at <https://www.curseforge.com/project/create> (game: World of Warcraft, class: Addons).
The category and field names below are from memory of the CurseForge form; pick the closest match if a label differs.

## Before you publish

1. **Get permission from WoW-Professions.com.** The addon ships their guide data, including short quoted lines about recipe sources. Attribution is not permission. Use the contact page on the site, explain what the addon does, and link the repository. Keep their reply.
2. **Agree the name with them** if you want their site name in it (see "Name").
3. **Test in the game** on at least one client. Everything so far has only run in a simulation.

CurseForge moderators review new projects, and a project built on another site's content is more likely to be approved, and to stay up, if you can show that permission.

## Fields

| Field | Value |
| --- | --- |
| **Name** | `Profession Leveling Companion` |
| **Summary** | `In-game viewer for the WoW-Professions.com leveling guides: follows your skill, shopping list with what you own, recipe sources and waypoints. All versions.` |
| **Description** | Paste [description.md](description.md). |
| **Logo** | [icon.png](icon.png) (512 x 512 PNG). |
| **Main category** | Professions |
| **Additional categories** | Quests & Leveling; Map & Minimap |
| **License** | All Rights Reserved (see "License") |
| **Source URL** | Your GitHub repository URL |
| **Issues URL** | The same URL with `/issues` |
| **Language** | English |

### Name

`Profession Leveling Companion` is the recommendation: it says what the addon does and does not present it as an official WoW-Professions product. The site is credited in the summary and at the top of the description.

Alternatives:

- `Profession Guide Viewer`
- `Leveling Guides for Professions`
- `WoW-Professions Guides (Unofficial)`, only with the site's agreement to use its name

Availability on CurseForge has not been checked. The in-game title (the `## Title:` line of the `.toc` and `ns.TITLE` in `Flavor.lua`) is set to this name; change both if you pick another. The addon folder stays `WoWProfessions`.

### Summary

156 characters. CurseForge shows it in search results, so it carries the site credit.

### License

Recommended: **All Rights Reserved**. The download contains guide data you do not own, so an open license such as MIT would appear to grant rights you cannot give. If you want the code itself to be open, say so in the repository README and keep the CurseForge setting as it is.

## Game versions to tick on upload

Taken from the `## Interface:` line of the `.toc` on 2026-12-03. The daily updater keeps that line current, so check it again when you upload.

| Client | Version | Interface |
| --- | --- | --- |
| Retail (Midnight) | 12.1.7 | 120107 |
| Mists of Pandaria Classic | 5.5.4 | 50504 |
| Cataclysm Classic | 4.4.2 | 40402 |
| Titan Reforged | 3.80.2 | 38002 |
| Wrath of the Lich King Classic | 3.4.5 | 30405 |
| Burning Crusade Classic | 2.5.6 | 20506 |
| WoW Forever | 1.60.1 | 16001 |
| Classic Era | 1.15.9 | 11509 |

## Relations

Both as **Optional dependency**:

- TomTom
- QuestieDB

## Releasing from GitHub

Uploads are done by `.github/workflows/release.yml`, which runs the
[BigWigs packager](https://github.com/BigWigsMods/packager). `.pkgmeta` tells it
to ship only the `WoWProfessions` folder. You do not upload zips by hand.

### One-time setup

1. Push the repository to GitHub.
2. Create the CurseForge project with the fields above. Skip the file upload.
3. Copy the **project ID** from the "About Project" box on the project page and
   put it in `WoWProfessions/WoWProfessions.toc` (done: it is set to 1849080):
   `## X-Curse-Project-ID: 1849080`. If it were `0`, nothing would be sent to CurseForge.
4. Create a CurseForge **API token** (author settings, "API tokens").
5. In the GitHub repository: Settings -> Secrets and variables -> Actions ->
   New repository secret. Name `CF_API_TOKEN`, value the token.
6. On CurseForge, set the project's Source and Issues links to the repository.

### Check it without uploading

Actions tab -> "Package and release" -> Run workflow, leaving "dry run" ticked.
It builds the zip and attaches it to the run as `addon-zip`. Open it and check
that it holds one `WoWProfessions` folder with the `.toc` directly inside, and
no `tools` or `curseforge` folder. This has not been run yet.

### Make a release

```powershell
git tag -a v1.0.0-beta1 -m "First beta"
```

```powershell
git push origin v1.0.0-beta1
```

- The tag is the version: the packager writes it into the `.toc`
  (`## Version: @project-version@`), so there is no version number to edit.
- A tag containing `beta` or `alpha` is uploaded as that release type. Use
  `v1.0.0` for a full release once it has been tested in game.
- The changelog is built from the commit messages since the previous tag.
- Game versions are read from the `## Interface:` line, which the daily updater
  keeps current.
- A GitHub release with the same zip is created as well.

### Data updates

Once you have pushed a first version tag, the daily data workflow releases by
itself: when the guide data changed it commits it, tags
`<your latest version>-data.<date>` (for example `v1.0.0-data.20261203`) and
runs the release workflow. Days without changes release nothing. Until a first
version tag exists, it only commits.

## Screenshots

CurseForge listings do much better with images. Once the addon runs in game, take:

1. The guide window with "you are here" on a skill range
2. The guide open beside the profession window
3. A recipe line with "[click for waypoint]" and a TomTom arrow
4. The shopping list showing owned counts
