-- Milestone 1 proof of concept (UNVERIFIED: written without access to a Mac).
--
-- Purpose: enumerate the FULL Music library and test which strategy turns a
-- track's `location` into a usable POSIX path, on this macOS version.
--
-- Usage (Terminal, from the project root):
--   osascript tools/poc/dump_library.applescript 25  > /tmp/poc_25.tsv    # first 25 tracks
--   osascript tools/poc/dump_library.applescript     > /tmp/poc_all.tsv   # whole library
--
-- Output: a "#" header line with counts, then one TSV row per track:
--   idx  pid  cloudStatus  name  artist  albumArtist  album  year  track  disc
--   hfs(location as text)  posixViaAlias  posixDirect  existsOnDisk(1/0/-)
--
-- Things to look at in the result:
--   * Does "# library tracks" match the track count shown in Music?  (full library, not selection)
--   * Which of posixViaAlias / posixDirect works, and do both work with accents/apostrophes?
--   * Which rows have location = (missing value)? Are they cloud-only tracks?
--   * Does existsOnDisk = 1 for rows with a path?

on run argv
	set maxN to 0
	if (count of argv) > 0 then set maxN to (item 1 of argv) as integer

	set libCount to 0
	set total to 0
	set pids to {}
	set names to {}
	set artists to {}
	set albumArtists to {}
	set albums to {}
	set years to {}
	set trackNums to {}
	set discNums to {}
	set clouds to {}
	set locs to {}

	tell application "Music"
		set lib to library playlist 1
		set libCount to count of tracks of lib
		set total to libCount
		if maxN > 0 and maxN < total then set total to maxN
		if total = 0 then return "# library tracks: 0 (empty library)"

		-- Bulk property fetches: one Apple event per property instead of one per track.
		set pids to my asList(persistent ID of (tracks 1 thru total of lib))
		set names to my asList(name of (tracks 1 thru total of lib))
		set artists to my asList(artist of (tracks 1 thru total of lib))
		set albumArtists to my asList(album artist of (tracks 1 thru total of lib))
		set albums to my asList(album of (tracks 1 thru total of lib))
		set years to my asList(year of (tracks 1 thru total of lib))
		set trackNums to my asList(track number of (tracks 1 thru total of lib))
		set discNums to my asList(disc number of (tracks 1 thru total of lib))
		try
			set clouds to my asList(cloud status of (tracks 1 thru total of lib))
		on error
			set clouds to {}
		end try

		-- `location` is missing for non-file tracks; try bulk first, fall back per track.
		try
			set locs to my asList(location of (tracks 1 thru total of lib))
		on error
			set locs to {}
			repeat with i from 1 to total
				try
					set end of locs to (location of track i of lib)
				on error
					set end of locs to missing value
				end try
			end repeat
		end try
	end tell

	set out to "# library tracks: " & libCount & "  dumped: " & total & linefeed
	repeat with i from 1 to total
		set loc to item i of locs
		set hfs to ""
		set viaAlias to ""
		set viaDirect to ""
		set onDisk to "-"
		if loc is missing value then
			set hfs to "(missing value)"
		else
			try
				set hfs to loc as text
			on error e
				set hfs to "ERR: " & e
			end try
			try
				set viaAlias to POSIX path of (loc as alias)
			on error e
				set viaAlias to "ERR: " & e
			end try
			try
				set viaDirect to POSIX path of loc
			on error e
				set viaDirect to "ERR: " & e
			end try
			set p to viaAlias
			if p starts with "ERR:" or p is "" then set p to viaDirect
			if p does not start with "ERR:" and p is not "" then
				try
					do shell script "test -e " & quoted form of p
					set onDisk to "1"
				on error
					set onDisk to "0"
				end try
			end if
		end if

		set cloudText to ""
		if (count of clouds) ≥ i then
			try
				set cloudText to (item i of clouds) as text
			on error
				set cloudText to "?"
			end try
		end if

		set out to out & i & tab & my s(item i of pids) & tab & cloudText & tab & my s(item i of names) & tab & my s(item i of artists) & tab & my s(item i of albumArtists) & tab & my s(item i of albums) & tab & my s(item i of years) & tab & my s(item i of trackNums) & tab & my s(item i of discNums) & tab & hfs & tab & viaAlias & tab & viaDirect & tab & onDisk & linefeed
	end repeat
	return out
end run

-- A single-element bulk result can come back as a bare value instead of a list.
on asList(x)
	if class of x is list then return x
	return {x}
end asList

-- Text-safe rendering: missing value -> "", strip tabs/newlines so rows stay intact.
on s(x)
	if x is missing value then return ""
	set t to x as text
	set AppleScript's text item delimiters to {tab, linefeed, return}
	set parts to text items of t
	set AppleScript's text item delimiters to " "
	set t to parts as text
	set AppleScript's text item delimiters to ""
	return t
end s
