#!/usr/bin/env python3
"""
library_audit.py - find missing or inconsistent data in your Apple Music library.

Read-only. It asks the Music app for every track's metadata (it never changes
anything), then writes two files you can open on your Mac:

  library-audit.html   a report grouped by problem and by album
  library-audit.csv    every track with a column listing its problems

Usage (from the repo folder, Terminal):

  python3 tools/library_audit.py                 # whole library, opens the report
  python3 tools/library_audit.py --limit 50      # quick test with 50 tracks
  python3 tools/library_audit.py --out ~/Desktop/audit --no-open

Needs only Python 3 (no extra packages). The first run makes macOS ask whether
Terminal (or your editor) may control Music: click OK.
"""

import argparse
import csv
import datetime
import html
import os
import subprocess
import sys
import tempfile
from collections import Counter, defaultdict

RS = "\x1e"  # record separator (between tracks)
US = "\x1f"  # unit separator (between fields)

FIELDS = ["name", "artist", "album_artist", "album", "year", "track_no", "disc_no",
          "genre", "location", "cls", "kind", "cloud", "pid"]

APPLESCRIPT = r'''
on txt(v)
	if v is missing value then return ""
	try
		return v as text
	on error
		return ""
	end try
end txt

set RS to character id 30
set US to character id 31

tell application "Music"
	set nameList to name of TRACKS
	set artistList to artist of TRACKS
	set albumArtistList to album artist of TRACKS
	set albumList to album of TRACKS
	set yearList to year of TRACKS
	set trackNoList to track number of TRACKS
	set discNoList to disc number of TRACKS
	set genreList to genre of TRACKS
	set locList to location of TRACKS
	set classList to class of TRACKS
	set kindList to kind of TRACKS
	set cloudList to cloud status of TRACKS
	set pidList to persistent ID of TRACKS
end tell

set outLines to {}
repeat with i from 1 to (count of nameList)
	set locText to ""
	set locItem to item i of locList
	if locItem is not missing value then
		try
			set locText to POSIX path of locItem
		end try
	end if
	set rec to my txt(item i of nameList) & US & my txt(item i of artistList) & US & my txt(item i of albumArtistList) & US & my txt(item i of albumList) & US & my txt(item i of yearList) & US & my txt(item i of trackNoList) & US & my txt(item i of discNoList) & US & my txt(item i of genreList) & US & locText & US & my txt(item i of classList) & US & my txt(item i of kindList) & US & my txt(item i of cloudList) & US & my txt(item i of pidList)
	set end of outLines to rec
end repeat

set AppleScript's text item delimiters to RS
set outText to outLines as text
set AppleScript's text item delimiters to ""
return outText
'''


# ----------------------------------------------------------------- reading --

def read_from_music(limit):
    if limit:
        tracks = "(tracks 1 thru %d of library playlist 1)" % limit
    else:
        tracks = "(every track of library playlist 1)"
    script = APPLESCRIPT.replace("TRACKS", tracks)
    with tempfile.NamedTemporaryFile("w", suffix=".applescript", delete=False, encoding="utf-8") as f:
        f.write(script)
        path = f.name
    print("Reading your Music library (this can take up to a minute)...", flush=True)
    try:
        proc = subprocess.run(["/usr/bin/osascript", path], capture_output=True, text=True, encoding="utf-8")
    except FileNotFoundError:
        sys.exit("osascript was not found. This script must run on a Mac.")
    finally:
        os.unlink(path)
    if proc.returncode != 0:
        msg = proc.stderr.strip()
        hint = ""
        if "-1743" in msg or "not allowed" in msg.lower():
            hint = ("\nmacOS blocked the request. Open System Settings > Privacy & Security > "
                    "Automation, allow your Terminal (or editor) to control Music, and run again.")
        sys.exit("Music could not be read:\n%s%s" % (msg, hint))
    return proc.stdout


def parse(raw):
    tracks, bad = [], 0
    raw = raw.strip("\n\r")
    if not raw:
        return tracks, bad
    for rec in raw.split(RS):
        parts = rec.split(US)
        if len(parts) != len(FIELDS):
            bad += 1
            continue
        t = dict(zip(FIELDS, [p.strip() for p in parts]))
        t["year_n"] = to_int(t["year"])
        t["track_n"] = to_int(t["track_no"])
        t["disc_n"] = to_int(t["disc_no"])
        t["artist_eff"] = t["album_artist"] or t["artist"]
        tracks.append(t)
    return tracks, bad


def to_int(s):
    try:
        return int(float(s))
    except (TypeError, ValueError):
        return 0


# ---------------------------------------------------------------- analysis --

ISSUES = [
    # id, title, what it means / how it matters
    ("no_file", "No file on this Mac",
     "Streaming-only, not downloaded from iCloud, file missing, or no file at all. These cannot be exported until the file is on the Mac."),
    ("in_trash", "File is in the Trash",
     "The song still points at a file in the Trash. Restore the file or remove the song from Music."),
    ("no_year", "Missing year",
     "Year is empty or 0. Grooveyard would put these albums in an 'Unknown Year' folder."),
    ("bad_year", "Suspicious year",
     "Year is before 1900 or in the future."),
    ("year_conflict", "Songs of one album have different years",
     "Same album, different years. The album folder uses the most common year, but it is better to make them agree."),
    ("no_album_artist", "Missing Album Artist",
     "Blank Album Artist. The artist folder falls back to the song's Artist, which can split one album across several folders (for example 'feat.' songs)."),
    ("album_artist_split", "Same album, different artists",
     "Songs in the same album and folder have different Album Artists (or none), so the album may be split into several folders."),
    ("no_artist", "Missing Artist", "Blank Artist on the song."),
    ("no_album", "Missing album", "Blank album. These go into 'Unknown Album'."),
    ("no_track_number", "Missing track number",
     "Track number is empty or 0, so file names cannot start with 01, 02..."),
    ("dup_track_number", "Duplicate track numbers",
     "Two songs of the same album and disc share a track number."),
    ("no_disc_number", "Missing disc number",
     "Other songs in this album have a disc number, these do not."),
    ("no_genre", "Missing genre", "Blank genre (does not affect folders)."),
]
ISSUE_TITLE = {i: t for i, t, _ in ISSUES}


def analyze(tracks):
    """Adds t['issues'] (list of issue ids) to every track, and returns the album groups."""
    this_year = datetime.date.today().year
    albums = defaultdict(list)  # (artist_eff, album) casefolded -> tracks
    for t in tracks:
        t["issues"] = []
        albums[(t["artist_eff"].casefold(), t["album"].casefold())].append(t)

    def add(t, issue):
        if issue not in t["issues"]:
            t["issues"].append(issue)

    for t in tracks:
        low_loc = t["location"].lower()
        if not t["location"]:
            add(t, "no_file")
        elif "/.trash/" in low_loc or "/.trashes/" in low_loc:
            add(t, "in_trash")
        if t["year_n"] <= 0:
            add(t, "no_year")
        elif t["year_n"] < 1900 or t["year_n"] > this_year + 1:
            add(t, "bad_year")
        if not t["album_artist"]:
            add(t, "no_album_artist")
        if not t["artist"]:
            add(t, "no_artist")
        if not t["album"]:
            add(t, "no_album")
        if t["track_n"] <= 0:
            add(t, "no_track_number")
        if not t["genre"]:
            add(t, "no_genre")

    for (artist_key, album_key), group in albums.items():
        if not album_key:
            continue
        years = Counter(t["year_n"] for t in group if t["year_n"] > 0)
        if len(years) > 1:
            for t in group:
                add(t, "year_conflict")
        if any(t["disc_n"] > 0 for t in group):
            for t in group:
                if t["disc_n"] <= 0:
                    add(t, "no_disc_number")
        seen = defaultdict(list)
        for t in group:
            if t["track_n"] > 0:
                seen[(max(t["disc_n"], 1), t["track_n"])].append(t)
        for same in seen.values():
            if len(same) > 1:
                for t in same:
                    add(t, "dup_track_number")

    # Same album name in the same folder but different artists.
    by_folder = defaultdict(list)
    for t in tracks:
        if t["album"] and t["location"]:
            by_folder[(os.path.dirname(t["location"]), t["album"].casefold())].append(t)
    for group in by_folder.values():
        names = {t["artist_eff"].casefold() for t in group}
        if len(names) > 1:
            for t in group:
                add(t, "album_artist_split")
    return albums


def why_no_file(t):
    cls, kind, cloud = t["cls"].lower(), t["kind"].lower(), t["cloud"].lower()
    if "url" in cls or "shared" in cls:
        return "streaming / URL track"
    if cloud in ("purchased", "matched", "uploaded"):
        return "in iCloud, not downloaded (%s)" % cloud
    if "apple music" in kind:
        return "Apple Music streaming track"
    return "no file recorded in Music"


# ------------------------------------------------------------------ output --

def write_csv(tracks, path):
    cols = ["artist", "album_artist", "album", "name", "year", "track_no", "disc_no",
            "genre", "kind", "location", "persistent_id", "problems"]
    with open(path, "w", newline="", encoding="utf-8-sig") as f:  # BOM so Excel/Numbers read accents
        w = csv.writer(f)
        w.writerow(cols)
        for t in sorted(tracks, key=sort_key):
            w.writerow([t["artist"], t["album_artist"], t["album"], t["name"], t["year"],
                        t["track_no"], t["disc_no"], t["genre"], t["kind"], t["location"], t["pid"],
                        "; ".join(ISSUE_TITLE[i] for i in t["issues"])])


def sort_key(t):
    return (t["artist_eff"].casefold(), t["album"].casefold(), t["disc_n"], t["track_n"], t["name"].casefold())


def e(s):
    return html.escape(s, quote=True)


def album_label(t):
    return "%s — %s" % (t["artist_eff"] or "(no artist)", t["album"] or "(no album)")


def track_line(t, issue):
    num = "%02d" % t["track_n"] if t["track_n"] > 0 else "--"
    if t["disc_n"] > 0:
        num = "%d-%s" % (t["disc_n"], num)
    extra = []
    if issue in ("no_year", "bad_year", "year_conflict"):
        extra.append("year: %s" % (t["year"] if t["year_n"] > 0 else "none"))
    if issue in ("no_album_artist", "album_artist_split", "no_artist"):
        extra.append("artist: %s" % (t["artist"] or "none"))
        extra.append("album artist: %s" % (t["album_artist"] or "none"))
    if issue == "no_genre":
        extra.append("genre: none")
    if issue == "no_file":
        extra.append(why_no_file(t))
    if issue == "in_trash":
        extra.append(t["location"])
    if issue in ("no_track_number", "dup_track_number", "no_disc_number"):
        extra.append("track %s, disc %s" % (t["track_no"] or "none", t["disc_no"] or "none"))
    tail = " <span class='x'>%s</span>" % e(" · ".join(extra)) if extra else ""
    return "<li><span class='n'>%s</span> %s%s</li>" % (e(num), e(t["name"] or "(no title)"), tail)


def section_html(issue, desc, tracks, albums):
    affected = [t for t in tracks if issue in t["issues"]]
    if not affected:
        return ""
    groups = defaultdict(list)
    split = issue == "album_artist_split"
    for t in affected:
        if split:  # one entry per album folder, listing all the artist variants
            groups[(t["album"].casefold(), os.path.dirname(t["location"]))].append(t)
        else:
            groups[(t["artist_eff"].casefold(), t["album"].casefold())].append(t)
    rows = []
    for key in sorted(groups):
        g = sorted(groups[key], key=sort_key)
        if split:
            variants = sorted({t["artist_eff"] or "(none)" for t in g})
            head = "%s \u2014 %s" % (g[0]["album"], " / ".join(variants))
            note = "%d songs" % len(g)
        else:
            total = len(albums[key])
            head = album_label(g[0])
            note = "%d of %d songs" % (len(g), total) if total != len(g) else "%d songs" % len(g)
        if issue == "year_conflict":
            years = Counter(t["year_n"] for t in albums[key] if t["year_n"] > 0)
            note += " \u00b7 years: " + ", ".join("%d (%d)" % (y, c) for y, c in sorted(years.items()))
        elif issue in ("no_year", "bad_year"):
            years = sorted({t["year_n"] for t in albums[key] if t["year_n"] > 0})
            if years:
                note += " \u00b7 other songs say: " + ", ".join(str(y) for y in years)
        rows.append("<details class='entry'><summary><b>%s</b> <span class='x'>%s</span></summary><ul>%s</ul></details>"
                    % (e(head), e(note), "".join(track_line(t, issue) for t in g)))
    n_albums = len(groups)
    return ("<section id='%s'><h2>%s <span class='count'>%d songs · %d album%s</span></h2><p class='desc'>%s</p>%s</section>"
            % (issue, e(ISSUE_TITLE[issue]), len(affected), n_albums, "" if n_albums == 1 else "s", e(desc), "".join(rows)))


CSS = """
:root{--paper:#F5ECD7;--ivory:#FBF5E6;--ink:#2B1D14;--sepia:#6B5A4A;--tan:#D9C9A3;--teal:#0F766E;--amber:#F5B83D}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font:16px/1.5 system-ui,-apple-system,sans-serif}
main{max-width:980px;margin:0 auto;padding:32px 20px 96px}
h1{font:800 34px/1.1 Georgia,serif;margin:0 0 6px}
h2{font:700 22px/1.2 Georgia,serif;margin:0 0 4px}
.sub,.desc,.x{color:var(--sepia)}
.x{font-size:13px}
.card{background:var(--ivory);border:2px solid var(--ink);border-radius:12px;box-shadow:4px 4px 0 var(--ink);padding:16px 20px;margin:20px 0}
table{border-collapse:collapse;width:100%}
td,th{padding:6px 8px;border-bottom:1px solid var(--tan);text-align:left}
td.num{text-align:right;font-variant-numeric:tabular-nums}
a{color:var(--teal)}
section{margin-top:40px}
.count{font:700 13px ui-monospace,monospace;background:var(--amber);border:2px solid var(--ink);border-radius:999px;padding:2px 10px;margin-left:8px;vertical-align:middle}
details.entry{background:var(--ivory);border:1px solid var(--tan);border-radius:8px;padding:8px 12px;margin:6px 0}
details.entry summary{cursor:pointer}
ul{margin:8px 0 4px 0;padding-left:0;list-style:none}
li{padding:2px 0;border-top:1px dotted var(--tan)}
.n{font:13px ui-monospace,monospace;color:var(--sepia);display:inline-block;min-width:38px}
#q{width:100%;padding:10px 12px;font-size:16px;border:2px solid var(--ink);border-radius:8px;background:var(--ivory)}
.tip li{border:0;padding:2px 0}
"""

JS = """
const q=document.getElementById('q');
q.addEventListener('input',()=>{const v=q.value.toLowerCase();
document.querySelectorAll('details.entry').forEach(d=>{d.style.display=d.textContent.toLowerCase().includes(v)?'':'none'});});
"""


def write_html(tracks, albums, path, bad_records):
    counts = {i: sum(1 for t in tracks if i in t["issues"]) for i, _, _ in ISSUES}
    clean = sum(1 for t in tracks if not t["issues"])
    now = datetime.datetime.now().strftime("%Y-%m-%d %H:%M")
    rows = "".join(
        "<tr><td><a href='#%s'>%s</a></td><td class='num'>%d</td><td class='num'>%.1f%%</td></tr>"
        % (i, e(t), counts[i], 100.0 * counts[i] / max(len(tracks), 1))
        for i, t, _ in ISSUES if counts[i])
    if not rows:
        rows = "<tr><td colspan='3'>No problems found.</td></tr>"
    body = "".join(section_html(i, d, tracks, albums) for i, _, d in ISSUES)
    warn = ("<p class='x'>%d records could not be read and were skipped.</p>" % bad_records) if bad_records else ""
    page = """<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Library audit</title>
<style>%s</style></head><body><main>
<h1>Library audit</h1>
<p class="sub">%d songs read on %s · %d without any problem · read-only, nothing was changed in Music.</p>%s
<div class="card"><table><tr><th>Problem</th><th class="num">Songs</th><th class="num">Share</th></tr>%s</table></div>
<div class="card tip"><b>How to fix things in Music</b><ul>
<li>Find the album, select all its songs, press ⌘I (Get Info) and choose "Edit" when asked about multiple items.</li>
<li>Change the field once (for example Year or Album Artist) and press OK; it applies to every selected song.</li>
<li>Run this script again afterwards to check. The CSV lists every song with its problems if you prefer to sort it yourself.</li></ul></div>
<input id="q" type="search" placeholder="Filter albums or songs (artist, album, title)...">
%s
</main><script>%s</script></body></html>""" % (CSS, len(tracks), now, clean, warn, rows, body, JS)
    with open(path, "w", encoding="utf-8") as f:
        f.write(page)
    return counts


# -------------------------------------------------------------------- main --

def main():
    ap = argparse.ArgumentParser(description="Find missing or inconsistent data in your Apple Music library (read-only).")
    ap.add_argument("--out", default="~/Desktop/library-audit", help="folder for the report (default: ~/Desktop/library-audit)")
    ap.add_argument("--limit", type=int, default=0, help="only read the first N songs (quick test)")
    ap.add_argument("--input", help="parse a saved raw dump instead of asking Music (for testing)")
    ap.add_argument("--no-open", action="store_true", help="do not open the report when done")
    args = ap.parse_args()

    if args.input:
        with open(args.input, encoding="utf-8") as f:
            raw = f.read()
    else:
        raw = read_from_music(args.limit)
    tracks, bad = parse(raw)
    if not tracks:
        sys.exit("No songs were read. Is your library empty, or did Music refuse access?")

    albums = analyze(tracks)
    out = os.path.expanduser(args.out)
    os.makedirs(out, exist_ok=True)
    html_path = os.path.join(out, "library-audit.html")
    csv_path = os.path.join(out, "library-audit.csv")
    counts = write_html(tracks, albums, html_path, bad)
    write_csv(tracks, csv_path)

    print("\nRead %d songs." % len(tracks))
    for i, title, _ in ISSUES:
        if counts[i]:
            print("  %5d  %s" % (counts[i], title))
    print("\nReport: %s\nCSV:    %s" % (html_path, csv_path))
    if not args.no_open and sys.platform == "darwin":
        subprocess.run(["open", html_path])


if __name__ == "__main__":
    main()
