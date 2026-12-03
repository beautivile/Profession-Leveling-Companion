#!/usr/bin/env python3
"""Refresh the WoWProfessions addon data from https://www.wow-professions.com

WoW addons cannot reach the internet from inside the game, so "keeping the
addon up to date" means re-running this script: it reads the site's sitemap,
downloads every profession leveling guide, pulls out the structured facts
(shopping lists and "craft N x <recipe>" steps per skill range) and rewrites
the Lua files in WoWProfessions/Data/.  It also refreshes the Interface
versions in the .toc so the addon is not flagged "out of date".

All guide data belongs to WoW-Professions.com.  This script deliberately does
NOT copy the guides' prose - only item/spell IDs, quantities, skill ranges and
a link back to the full guide on the site.

Usage:   python tools/update_data.py [--force] [--only FLAVOR] [--delay SECONDS]
Requires only the Python 3.9+ standard library.
"""
from __future__ import annotations

import argparse
import datetime as dt
import html
import json
import re
import sys
import time
import urllib.error
import urllib.request
from html.parser import HTMLParser
from pathlib import Path

SITE = "https://www.wow-professions.com"
SITE_NAME = "WoW-Professions.com"
USER_AGENT = "WoWProfessionsAddonUpdater/1.0 (addon data sync; honors robots.txt)"
INTERFACE_SOURCE = "https://warcraft.wiki.gg/wiki/Template:LatestPatchInfo?action=raw"

ROOT = Path(__file__).resolve().parent.parent
ADDON = ROOT / "WoWProfessions"
DATA_DIR = ADDON / "Data"
CACHE_DIR = Path(__file__).resolve().parent / ".cache"

# (url path regex, flavor, expansion key, expansion display name, expansion level)
# "flavor" is the game client the data is shown in (see WoWProfessions/Flavor.lua).
# "level" matches the game's LE_EXPANSION_* numbering and is used on retail to
# pre-select the newest expansion.  The profession slug is the named group "p".
RULES = [
    (r"^classic/(?P<p>.+)-leveling-guide-classic-wow$", "vanilla", "classic", "Classic Era", 0),
    (r"^forever/(?P<p>.+)-leveling-guide$", "forever", "forever", "WoW Forever", 0),
    (r"^tbc/(?P<p>.+)-leveling-guide-(?:burning-crusade|tbc)-classic$", "tbc", "tbc", "Burning Crusade Classic", 1),
    (r"^wotlk/(?P<p>.+)-leveling-guide-wotlk-classic$", "wrath", "wotlk", "Wrath of the Lich King Classic", 2),
    (r"^cataclysm/(?P<p>.+)-leveling-guide-cataclysm-classic$", "cata", "cataclysm", "Cataclysm Classic", 3),
    (r"^mop/(?P<p>.+)-leveling-guide(?:-and-overview)?(?:-mop-classic)?$", "mists", "mop", "Mists of Pandaria Classic", 4),
    # Retail
    (r"^guides/wow-(?P<p>.+)-leveling-guide$", "retail", "midnight", "Midnight", 11),
    (r"^the-war-within/khaz-algar-(?P<p>.+)-leveling-guide$", "retail", "tww", "The War Within", 10),
    (r"^guides/dragon-isles-(?P<p>.+)-leveling-guide-dragonflight$", "retail", "dragonflight", "Dragonflight", 9),
    (r"^guides/shadowlands-(?P<p>.+)-leveling-guide$", "retail", "shadowlands", "Shadowlands", 8),
    (r"^guides/zandalari-kul-tiran-bfa-(?P<p>.+)-leveling-guide$", "retail", "bfa", "Battle for Azeroth", 7),
    (r"^guides/legion-(?P<p>.+)-leveling$", "retail", "legion", "Legion", 6),
    (r"^guides/draenor-(?P<p>.+)-leveling$", "retail", "draenor", "Warlords of Draenor", 5),
    (r"^guides/pandaria-(?P<p>.+)-leveling$", "retail", "pandaria", "Mists of Pandaria", 4),
    (r"^guides/cataclysm-(?P<p>.+)-leveling$", "retail", "cataclysm", "Cataclysm", 3),
    (r"^guides/northrend-(?P<p>.+)-leveling$", "retail", "northrend", "Wrath of the Lich King", 2),
    (r"^guides/outland-(?P<p>.+)-leveling$", "retail", "outland", "The Burning Crusade", 1),
    (r"^guides/vanilla-(?P<p>.+)-leveling$", "retail", "vanilla", "Classic (Vanilla)", 0),
]
RULES = [(re.compile(rx), *rest) for rx, *rest in RULES]

FLAVOR_FILES = {
    "retail": "Retail.lua", "mists": "Mists.lua", "cata": "Cata.lua", "wrath": "Wrath.lua",
    "tbc": "TBC.lua", "forever": "Forever.lua", "vanilla": "Vanilla.lua",
}
# keys of the wiki's LatestPatchInfo template -> used for the .toc Interface line
INTERFACE_KEYS = ["standard", "mists", "cata", "wrath-titan", "wrath", "tbc", "camelot", "vanilla"]

MAX_NOTE = 140  # longer free-text is prose, not data: it stays on the site
MAX_SRC = 220   # "where to get this recipe" lines; longer ones stay on the site


# --------------------------------------------------------------------------- fetching
def fetch(url: str, cache_name: str | None = None, force: bool = False) -> str:
    """GET a URL (with ETag / Last-Modified revalidation when cached)."""
    headers = {"User-Agent": USER_AGENT, "Accept": "text/html,application/xml;q=0.9,*/*;q=0.5"}
    body_path = meta_path = None
    if cache_name:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        body_path = CACHE_DIR / (cache_name + ".html")
        meta_path = CACHE_DIR / (cache_name + ".json")
        if not force and body_path.exists() and meta_path.exists():
            meta = json.loads(meta_path.read_text("utf-8"))
            if meta.get("etag"):
                headers["If-None-Match"] = meta["etag"]
            if meta.get("last_modified"):
                headers["If-Modified-Since"] = meta["last_modified"]
    req = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=45) as resp:
            text = resp.read().decode("utf-8", "replace")
            if body_path:
                body_path.write_text(text, "utf-8")
                meta_path.write_text(json.dumps({
                    "url": url,
                    "etag": resp.headers.get("ETag"),
                    "last_modified": resp.headers.get("Last-Modified"),
                }), "utf-8")
            return text
    except urllib.error.HTTPError as e:
        if e.code == 304 and body_path:
            return body_path.read_text("utf-8")
        raise


# --------------------------------------------------------------------------- parsing
BLOCK_TAGS = {"h1", "h2", "h3", "h4", "p", "li", "td", "th"}
LINK_RE = re.compile(r"(item|spell)[=/](\d+)")
MARK = re.compile(r"\x01([is])(\d+)\x02(.*?)\x03", re.S)
# links to the site's own NPC pages (vendors, trainers): \x05<path>\x06<name>\x07
NPC_HREF = re.compile(r"^(?:https://www\.wow-professions\.com)?/((?:[a-z0-9-]+/)*npc/[a-z0-9/-]+)$")
NPC_MARK = re.compile(r"\x05(.*?)\x06(.*?)\x07", re.S)
WAY_RE = re.compile(r'/way #(\d+) (\d+(?:\.\d+)?) (\d+(?:\.\d+)?) ([^"<]*)')


class GuideParser(HTMLParser):
    """Flattens the <article> into blocks: (tag, class, text).

    Wowhead item/spell links are kept inline as \\x01<i|s><id>\\x02<name>\\x03
    and <br> becomes a newline, so several crafts in one paragraph can be split.
    """

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.blocks: list[tuple[str, str, str]] = []
        self.in_article = 0
        self.skip = 0
        self.tag = None
        self.cls = ""
        self.buf: list[str] = []
        self.link_open = None      # closing marker of the link being read
        self.div_block = False
        self.row = 0

    def flush(self):
        if self.tag:
            text = "".join(self.buf).replace("\xa0", " ")
            text = "\n".join(re.sub(r"[ \t\r\f\v]+", " ", ln).strip() for ln in text.split("\n"))
            text = re.sub(r"\n+", "\n", text).strip()
            if text:
                self.blocks.append((self.tag, self.cls, text))
        self.tag, self.cls, self.buf = None, "", []

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == "article":
            self.in_article += 1
            return
        if not self.in_article:
            return
        if tag in ("script", "style"):
            self.skip += 1
        elif tag == "tr":
            self.flush()
            self.row += 1
        elif tag in BLOCK_TAGS:
            self.flush()
            self.tag, self.cls = tag, a.get("class") or ""
            if tag == "td":
                self.cls = "row:%d" % self.row     # lets a table row be read as one line
        elif tag == "div" and re.search(r"route-range|gdskill", a.get("class") or ""):
            self.flush()
            self.tag, self.cls, self.div_block = "h3", "gdskill", True
        elif tag == "br":
            self.buf.append("\n")
        elif tag == "a":
            href = a.get("href") or ""
            m = LINK_RE.search(href)
            nm = NPC_HREF.match(href)
            if self.link_open or not self.tag:
                pass
            elif m and "wowhead" in href:
                self.buf.append("\x01%s%s\x02" % (m.group(1)[0], m.group(2)))
                self.link_open = "\x03"
            elif nm:
                self.buf.append("\x05%s\x06" % nm.group(1))
                self.link_open = "\x07"

    def handle_endtag(self, tag):
        if tag == "article":
            self.flush()
            self.in_article = max(0, self.in_article - 1)
        elif not self.in_article:
            return
        elif tag in ("script", "style"):
            self.skip = max(0, self.skip - 1)
        elif tag == "a" and self.link_open:
            self.buf.append(self.link_open)
            self.link_open = None
        elif tag in BLOCK_TAGS or (tag == "div" and self.div_block):
            self.flush()
            self.div_block = False

    def handle_data(self, data):
        if self.in_article and not self.skip and self.tag:
            self.buf.append(data.replace("\n", " "))


def plain(text: str) -> str:
    """Drop link markers, keeping the link text."""
    text = NPC_MARK.sub(lambda m: m.group(2), text)
    return re.sub(r"\s+", " ", MARK.sub(lambda m: m.group(3), text)).strip(" -–:")


RANGE_RE = re.compile(r"^(\d{1,3})\s*(?:[-\u2013]|to)\s*(\d{1,3})\b\s*:?\s*")
QTY_LINK = r"(\d[\d,]*)\s*x?\s*\x01([is])(\d+)\x02(.*?)\x03"
STEP_RE = re.compile(r"^(?:(\d{1,3})\s*[-\u2013]\s*(\d{1,3})\s*:?\s*)?(?:(?:Craft|Make)\s+)?" + QTY_LINK + r"\s*(.*)$", re.S)
SHOP_RE = re.compile(r"^" + QTY_LINK + r"\s*(.*)$", re.S)
PAREN_RANGE = re.compile(r"\((\d{1,3})\s*[-–]\s*(\d{1,3})\)\s*$")
SHOP_HEAD = re.compile(r"shopping list|materials? (?:needed|required|list)", re.I)


# Items that teach a recipe (Plans: X, Pattern: X, Formula: X ...)
RECIPE_ITEM = re.compile(r"^\[?(?:Plans|Pattern|Recipe|Formula|Schematic|Design|Manual|Technique)\s*:", re.I)


def recipe_marks(line: str) -> list[tuple[str, str, str]]:
    return [m for m in MARK.findall(line) if m[0] == "i" and RECIPE_ITEM.match(m[2].strip())]


def clean_name(text: str) -> str:
    return plain(text).strip("[]")


def short_note(text: str) -> str | None:
    text = plain(text)
    return text if text and len(text) <= MAX_NOTE else None


def parse_guide(page: str) -> dict:
    p = GuideParser()
    p.feed(page.replace("\ufffd", "'"))
    p.close()
    title = ""
    m = re.search(r"<h1[^>]*>(.*?)</h1>", page, re.S) or re.search(r"<title>(.*?)</title>", page, re.S)
    if m:
        title = html.unescape(re.sub(r"<[^>]+>", "", m.group(1))).strip()

    shopping: list[dict] = []
    sections: list[dict] = []
    in_shopping = False
    shop_label = None
    cur = None      # current skill-range section
    pending_sub = None   # table layouts: range cell, then recipe cell, then materials cell
    last_step = None
    label = None    # e.g. "Alternative recipes", applies to the following steps
    recipes: list[dict] = []     # recipe sources mentioned outside a skill range
    rows: dict[str, list[str]] = {}
    for tag, cls, text in p.blocks:
        if tag == "td":
            rows.setdefault(cls, []).append(text.replace("\n", " "))
    rows_done: set[str] = set()

    def add_recipe(line, tag, cls):
        """Record a line that says where a recipe item comes from. True if it did."""
        if tag == "td":
            if cls in rows_done:
                return True
            line = " - ".join(rows[cls])
            rows_done.add(cls)
        marks = recipe_marks(line)
        if not marks:
            return False
        target = cur["recipes"] if cur is not None else recipes
        src = plain(line)
        t, rid, name = marks[0]
        entry = {"n": 0, "t": t, "id": int(rid), "name": clean_name(name)}
        npcs = []
        for path, _name in NPC_MARK.findall(line):
            if path not in npcs:
                npcs.append(path)
        if npcs:
            entry["npcs"] = npcs      # resolved to map coordinates in main()
        if len(src) <= MAX_SRC and src.strip(" .[]") != entry["name"]:
            entry["src"] = src
        if not any(r["id"] == entry["id"] and r.get("src") == entry.get("src") for r in target):
            target.append(entry)
        return True

    def open_section(lo, hi, origin):
        nonlocal cur, label, in_shopping
        cur = {"range": "%s - %s" % (lo, hi), "steps": [], "refs": [], "recipes": [], "origin": origin}
        sections.append(cur)
        label, in_shopping = None, False

    for tag, cls, text in p.blocks:
        flat = plain(text)
        if tag in ("h1", "h2", "h3", "h4"):
            rm = RANGE_RE.match(flat)
            is_range = bool(rm) and ("gdskill" in cls or rm.end() == len(flat))
            if is_range and in_shopping and "gdskill" not in cls and tag != "h2":
                shop_label = "%s - %s" % rm.groups()      # shopping list split per skill bracket
            elif is_range:
                open_section(rm.group(1), rm.group(2), "h")
            elif SHOP_HEAD.search(flat):
                in_shopping, shop_label, cur, label = True, None, None, None
            elif tag in ("h1", "h2"):
                in_shopping, cur, label = False, None, None
                pm = PAREN_RANGE.search(flat)
                if pm:
                    open_section(pm.group(1), pm.group(2), "h")
            elif not in_shopping:
                label = flat if len(flat) <= 60 else None
            pending_sub = last_step = None
            continue

        lines = [ln.strip() for ln in text.split("\n") if ln.strip()]
        # "1 - 30" on its own line (list item / paragraph) also opens a section
        if lines and tag in ("li", "p") and not in_shopping:
            rm = RANGE_RE.match(plain(lines[0]))
            if rm and rm.end() == len(plain(lines[0])) and "\x01" not in lines[0]:
                open_section(rm.group(1), rm.group(2), tag)
                lines = lines[1:]

        for line in lines:
            if in_shopping:
                sm = SHOP_RE.match(line) if tag in ("li", "td") else None
                if sm:
                    item = {"n": int(sm.group(1).replace(",", "")), "t": sm.group(2),
                            "id": int(sm.group(3)), "name": clean_name(sm.group(4))}
                    note = short_note(sm.group(5))
                    if note:
                        item["note"] = note
                    if shop_label:
                        item["label"] = shop_label
                    shopping.append(item)
                elif recipe_marks(line):
                    add_recipe(line, tag, cls)
                continue
            if cur is None:
                if recipe_marks(line):
                    add_recipe(line, tag, cls)
                continue
            if tag == "td":
                rm = RANGE_RE.match(plain(line))
                if rm and rm.end() == len(plain(line)):
                    pending_sub, last_step = "%s - %s" % rm.groups(), None
                    continue
                if last_step is not None and "mats" not in last_step and not STEP_RE.match(line)                         and not recipe_marks(line):
                    mats = short_note(line)
                    if mats:
                        last_step["mats"] = mats
                    last_step = None
                    continue
            sm = STEP_RE.match(line)
            if sm:
                step = {"n": int(sm.group(3).replace(",", "")), "t": sm.group(4),
                        "id": int(sm.group(5)), "name": clean_name(sm.group(6))}
                if sm.group(1):
                    step["sub"] = "%s - %s" % (sm.group(1), sm.group(2))
                elif tag == "td" and pending_sub:
                    step["sub"], pending_sub = pending_sub, None
                last_step = step if tag == "td" else None
                mats = short_note(sm.group(7))
                if mats:
                    step["mats"] = mats
                if label:
                    step["label"] = label
                cur["steps"].append(step)
            elif len(line) <= 40 and re.match(r"^alternative", plain(line), re.I):
                label = plain(line)
            elif recipe_marks(line):
                add_recipe(line, tag, cls)
            else:
                # not a craft step: remember only which items/spells the text refers to
                for t, rid, name in MARK.findall(line):
                    ref = {"n": 0, "t": t, "id": int(rid), "name": clean_name(name)}
                    if not any(r["id"] == ref["id"] and r["t"] == t for r in cur["refs"]):
                        cur["refs"].append(ref)

    # Drop empty ranges that are only navigation lists; keep heading ranges so
    # gathering guides (zone based, no craft steps) still show their brackets.
    kept, seen = [], set()
    any_steps = any(s["steps"] for s in sections)
    for s in sections:
        has_steps = bool(s["steps"])
        if not has_steps and (any_steps or s["origin"] != "h" or s["range"] in seen)                 and not s["refs"] and not s["recipes"]:
            continue
        if has_steps:
            ids = {(e["t"], e["id"]) for e in s["steps"]}
            s["refs"] = [r for r in s["refs"] if (r["t"], r["id"]) not in ids]
        seen.add(s["range"])
        del s["origin"]
        kept.append(s)
    return {"title": title, "shopping": shopping, "recipes": recipes, "sections": kept}


# --------------------------------------------------------------------------- Lua output
def lua_str(s: str) -> str:
    out = []
    for ch in s:
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif ch == "\n":
            out.append("\\n")
        elif ord(ch) < 32:
            continue
        else:
            out.append(ch)
    return '"' + "".join(out) + '"'


def lua_entry(e: dict) -> str:
    parts = ["n=%d" % e["n"], "t=%s" % lua_str(e["t"]), "id=%d" % e["id"], "name=%s" % lua_str(e["name"])]
    for k in ("sub", "mats", "note", "label", "src"):
        if e.get(k):
            parts.append("%s=%s" % (k, lua_str(e[k])))
    if e.get("way"):
        parts.append("way={%s}" % ", ".join(
            "{m=%d, x=%s, y=%s, name=%s}" % (w["m"], w["x"], w["y"], lua_str(w["name"])) for w in e["way"]))
    return "{" + ", ".join(parts) + "}"


def write_flavor(flavor: str, expansions: list[dict], stamp: str) -> str:
    L = [
        "-- " + "=" * 74,
        "-- AUTO-GENERATED by tools/update_data.py - do not edit by hand.",
        "--",
        "-- ALL DATA IN THIS FILE COMES FROM %s (%s)" % (SITE_NAME, SITE),
        "-- and remains the property of %s and its author." % SITE_NAME,
        "-- This addon is only a conduit to that information and claims none of it.",
        "-- Each guide links back to the full, original guide on the site.",
        "-- " + "=" * 74,
        "local _, ns = ...",
        "if ns.flavor ~= %s then return end" % lua_str(flavor),
        "",
        "ns.data = {",
        "  source = %s," % lua_str(SITE),
        "  updated = %s," % lua_str(stamp),
        "  expansions = {",
    ]
    for exp in expansions:
        L.append("    { key=%s, name=%s, level=%d, guides = {" % (lua_str(exp["key"]), lua_str(exp["name"]), exp["level"]))
        for g in exp["guides"]:
            L.append("      { prof=%s, title=%s," % (lua_str(g["prof"]), lua_str(g["title"])))
            L.append("        url=%s," % lua_str(g["url"]))
            L.append("        shopping = {")
            L.extend("          %s," % lua_entry(e) for e in g["shopping"])
            L.append("        },")
            if g["recipes"]:
                L.append("        recipes = {")
                L.extend("          %s," % lua_entry(e) for e in g["recipes"])
                L.append("        },")
            L.append("        sections = {")
            for s in g["sections"]:
                L.append("          { range=%s, steps = {" % lua_str(s["range"]))
                L.extend("            %s," % lua_entry(e) for e in s["steps"])
                for key in ("refs", "recipes"):
                    if s[key]:
                        L.append("          }, %s = {" % key)
                        L.extend("            %s," % lua_entry(e) for e in s[key])
                L.append("          } },")
            L.append("        },")
            L.append("      },")
        L.append("    } },")
    L += ["  },", "}", ""]
    return "\n".join(L)


STAMP_RE = re.compile(r'^  updated = "[^"]*",$', re.M)


def save_flavor(flavor: str, expansions: list[dict], stamp: str, allow_shrink: bool) -> str:
    """Write the data file only when the guide data really changed.

    The "updated" date therefore means "data last changed", and a scheduled run
    that finds nothing new leaves the file (and the git history) untouched.
    Returns "unchanged", "updated" or "refused".
    """
    path = DATA_DIR / FLAVOR_FILES[flavor]
    new = write_flavor(flavor, expansions, stamp)
    old = path.read_text("utf-8") if path.exists() else ""
    if old and STAMP_RE.sub("", old) == STAMP_RE.sub("", new):
        return "unchanged"
    # Safety net for unattended runs: a site redesign must not wipe the data.
    old_n, new_n = old.count("{n="), new.count("{n=")
    if old_n and new_n < old_n * 0.7 and not allow_shrink:
        print("REFUSED %s: entries dropped from %d to %d - the site layout probably changed. "
              "Check the parser, or pass --allow-shrink if this is expected." % (path.name, old_n, new_n))
        return "refused"
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    path.write_text(new, "utf-8", newline="\n")
    return "updated"


# --------------------------------------------------------------------------- NPC locations
def resolve_npcs(guides: list[dict], delay: float, force: bool, failures: list) -> int:
    """Turn the NPC page links on recipe-source lines into TomTom-style waypoints.

    Each NPC page on the site carries a "/way #<uiMapID> <x> <y> <name>" button;
    that is the only thing read from it.
    """
    entries = []
    for g in guides:
        for lst in [g["recipes"]] + [s["recipes"] for s in g["sections"]]:
            entries.extend(e for e in lst if e.get("npcs"))
    paths = sorted({p for e in entries for p in e["npcs"]})
    print("Looking up %d vendor/trainer locations ..." % len(paths))
    found: dict[str, dict] = {}
    for i, path in enumerate(paths, 1):
        try:
            page = fetch(SITE + "/" + path, cache_name="npc__" + path.replace("/", "__"), force=force)
        except urllib.error.HTTPError as e:
            if e.code in (404, 410):      # dead link on the site: simply no waypoint
                print("  [%3d/%d] no page for %s" % (i, len(paths), path))
                continue
            failures.append((SITE + "/" + path, str(e)))
            continue
        except Exception as e:  # noqa: BLE001
            failures.append((SITE + "/" + path, str(e)))
            continue
        m = WAY_RE.search(html.unescape(page))
        if m:
            found[path] = {"m": int(m.group(1)), "x": m.group(2), "y": m.group(3), "name": m.group(4).strip()}
        time.sleep(delay)
    for e in entries:
        way = [found[p] for p in e.pop("npcs") if p in found]
        if way:
            e["way"] = way
    return len(found)


# --------------------------------------------------------------------------- TOC interface
def update_interface() -> str | None:
    """Best effort: refresh the '## Interface:' line with the live client versions."""
    toc = ADDON / "WoWProfessions.toc"
    if not toc.exists():
        return None
    try:
        raw = fetch(INTERFACE_SOURCE)
    except Exception as e:  # noqa: BLE001 - optional step
        print("  (could not refresh interface versions: %s)" % e)
        return None
    found = {}
    for line in raw.splitlines():
        m = re.match(r"\s*\|([^=]+)=.*?\\!\\!(\d+\.\d+\.\d+)\\!\\!(\d{5,6})\\!\\!", line)
        if m:
            for key in m.group(1).split("|"):
                found[key.strip()] = m.group(3)
    versions = []
    for key in INTERFACE_KEYS:
        v = found.get(key)
        if v and v not in versions:
            versions.append(v)
    if len(versions) < 3:
        return None
    line = "## Interface: " + ", ".join(versions)
    text = toc.read_text("utf-8")
    new = re.sub(r"^## Interface:.*$", line, text, count=1, flags=re.M)
    if new != text:
        toc.write_text(new, "utf-8", newline="\n")
    return line


# --------------------------------------------------------------------------- main
def prof_name(slug: str) -> str:
    return slug.replace("-and-", " & ").replace("-", " ").title()


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--force", action="store_true", help="ignore the local page cache")
    ap.add_argument("--only", choices=sorted(FLAVOR_FILES), help="update a single game flavor")
    ap.add_argument("--allow-shrink", action="store_true",
                    help="write a data file even if it lost more than 30%% of its entries")
    ap.add_argument("--delay", type=float, default=0.5, help="seconds between requests (default 0.5)")
    args = ap.parse_args()

    print("Reading sitemap from %s ..." % SITE)
    sitemap = fetch(SITE + "/sitemap.xml")
    paths = sorted({html.unescape(u)[len(SITE) + 1:] for u in re.findall(r"<loc>\s*(.*?)\s*</loc>", sitemap)
                    if u.startswith(SITE + "/")})

    todo = []
    for path in paths:
        if "?" in path:  # robots.txt disallows query-string URLs
            continue
        for rx, flavor, key, name, level in RULES:
            m = rx.match(path)
            if m:
                if not args.only or args.only == flavor:
                    todo.append((path, m.group("p"), flavor, key, name, level))
                break
    print("Found %d leveling guides." % len(todo))

    flavors: dict[str, dict[str, dict]] = {}
    failures = []
    for i, (path, slug, flavor, key, name, level) in enumerate(todo, 1):
        url = SITE + "/" + path
        try:
            page = fetch(url, cache_name=path.replace("/", "__"), force=args.force)
            guide = parse_guide(page)
        except Exception as e:  # noqa: BLE001 - keep going, report at the end
            failures.append((url, str(e)))
            print("  [%3d/%d] FAILED %s: %s" % (i, len(todo), path, e))
            continue
        guide.update(prof=prof_name(slug), url=url)
        if not guide["title"]:
            guide["title"] = "%s %s" % (name, guide["prof"])
        exp = flavors.setdefault(flavor, {}).setdefault(key, {"key": key, "name": name, "level": level, "guides": []})
        exp["guides"].append(guide)
        nsteps = sum(len(s["steps"]) for s in guide["sections"])
        print("  [%3d/%d] %-70s %3d mats %3d ranges %3d steps" % (
            i, len(todo), path, len(guide["shopping"]), len(guide["sections"]), nsteps))
        time.sleep(args.delay)

    all_guides = [g for exps in flavors.values() for exp in exps.values() for g in exp["guides"]]
    n_way = resolve_npcs(all_guides, args.delay, args.force, failures)
    print("%d locations found." % n_way)

    if failures:
        # never overwrite good data with a partial download
        print("\n%d page(s) failed, no data files were written:" % len(failures))
        for url, err in failures:
            print("  %s -> %s" % (url, err))
        return 1

    stamp = dt.date.today().isoformat()
    refused = False
    for flavor, exps in sorted(flavors.items()):
        ordered = sorted(exps.values(), key=lambda e: -e["level"])
        for exp in ordered:
            exp["guides"].sort(key=lambda g: g["prof"])
        result = save_flavor(flavor, ordered, stamp, args.allow_shrink)
        refused = refused or result == "refused"
        print("%-9s %s (%d guides)" % (result, FLAVOR_FILES[flavor], sum(len(e["guides"]) for e in ordered)))

    line = update_interface()
    if line:
        print("TOC: " + line)

    if refused:
        return 2
    print("\nDone. Data courtesy of %s - please support the site." % SITE_NAME)
    return 0


if __name__ == "__main__":
    sys.exit(main())
