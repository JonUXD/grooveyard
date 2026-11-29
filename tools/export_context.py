#!/usr/bin/env python3
"""Bundle a project's text files into ONE .txt for pasting into a chat model.

Run from the repo root (or pass the folder as an argument):

    python3 tools/export_context.py                  # writes project_context.txt
    python3 tools/export_context.py --copy           # also copies it to the clipboard (macOS)
    python3 tools/export_context.py --exclude SPECIFICATION.md --exclude "docs/checkpoints/*"
    python3 tools/export_context.py --max-tokens 100000

The file starts with a list of every included file, then each file's full
contents under a header line showing its path. Inside a git repo it respects
.gitignore; elsewhere it walks the folder. Binary, oversized and secret-looking
files are skipped and reported. Token counts are rough estimates (chars / 3.5).
No network, no dependencies beyond the Python 3 standard library.
"""
import argparse
import fnmatch
import os
import subprocess
import sys
from datetime import datetime
from pathlib import Path

SKIP_DIRS = {".git", ".build", ".swiftpm", "DerivedData", "node_modules",
             "__pycache__", ".venv", "venv", "xcuserdata", ".idea"}
SKIP_FILES = {".DS_Store", "project_context.txt"}  # never re-bundle a previous bundle
# Never bundle anything that looks like a secret or a build artifact.
SKIP_PATTERNS = [".env", ".env.*", "*.pem", "*.key", "*.p12", "*.p8",
                 "*.mobileprovision", "*.dmg", "*.zip", "*.xcarchive"]
# Shown first, in this order, because they orient a fresh reader fastest.
PRIORITY = ["AGENTS.md", "CLAUDE.md", "PROJECT_STATUS.md", "ROADMAP.md"]
CHARS_PER_TOKEN = 3.5
RULE = "=" * 80


def est_tokens(text: str) -> int:
    return int(len(text) / CHARS_PER_TOKEN) + 1


def git_files(root: Path):
    """Tracked + untracked-but-not-ignored files, or None if not a git repo."""
    try:
        out = subprocess.run(
            ["git", "-C", str(root), "ls-files", "--cached", "--others",
             "--exclude-standard", "-z"],
            capture_output=True, check=True).stdout
    except (OSError, subprocess.CalledProcessError):
        return None
    return [p for p in out.decode("utf-8", "replace").split("\0") if p]


def walk_files(root: Path):
    found = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for name in filenames:
            found.append(os.path.relpath(os.path.join(dirpath, name), root))
    return found


def matches(rel: str, patterns) -> bool:
    base = os.path.basename(rel)
    return any(fnmatch.fnmatch(rel, p) or fnmatch.fnmatch(base, p) for p in patterns)


def read_text(path: Path, max_bytes: int):
    try:
        if path.stat().st_size > max_bytes:
            return None, "larger than size limit"
        data = path.read_bytes()
    except OSError as exc:
        return None, f"unreadable ({exc.strerror})"
    if b"\0" in data:
        return None, "binary"
    try:
        return data.decode("utf-8"), None
    except UnicodeDecodeError:
        return None, "not UTF-8 text"


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("root", nargs="?", default=".", help="project folder (default: .)")
    ap.add_argument("-o", "--output", default="project_context.txt",
                    help="output file (default: project_context.txt in the project folder)")
    ap.add_argument("--exclude", action="append", default=[], metavar="GLOB",
                    help="skip files matching this glob (repeatable)")
    ap.add_argument("--max-tokens", type=int, default=150_000,
                    help="warn if the estimated total exceeds this (default: 150000)")
    ap.add_argument("--max-file-kb", type=int, default=500,
                    help="skip any single file larger than this (default: 500)")
    ap.add_argument("--copy", action="store_true", help="also copy the result to the clipboard (macOS pbcopy)")
    args = ap.parse_args()

    root = Path(args.root).resolve()
    if not root.is_dir():
        print(f"error: {root} is not a folder", file=sys.stderr)
        return 2
    out_path = Path(args.output)
    if not out_path.is_absolute():
        out_path = root / out_path
    out_path = out_path.resolve()

    rels = git_files(root)
    source = "git (respects .gitignore)"
    if rels is None:
        rels, source = walk_files(root), "folder walk"

    included, skipped = [], []
    for rel in sorted(set(rels)):
        path = (root / rel)
        if path.resolve() == out_path or not path.is_file():
            continue
        parts = Path(rel).parts
        if any(p in SKIP_DIRS for p in parts[:-1]) or parts[-1] in SKIP_FILES:
            continue
        if matches(rel, SKIP_PATTERNS):
            skipped.append((rel, "secret/artifact pattern"))
            continue
        if matches(rel, args.exclude):
            skipped.append((rel, "excluded by --exclude"))
            continue
        text, why = read_text(path, args.max_file_kb * 1024)
        if text is None:
            skipped.append((rel, why))
            continue
        included.append((rel, text, est_tokens(text)))

    included.sort(key=lambda f: (PRIORITY.index(f[0]) if f[0] in PRIORITY else len(PRIORITY),
                                 f[0].lower()))
    total = sum(t for _, _, t in included)

    lines = [
        f"PROJECT BUNDLE: {root.name}",
        f"Generated: {datetime.now().strftime('%Y-%m-%d %H:%M')}   File source: {source}",
        f"Files included: {len(included)}   Estimated tokens: ~{total:,} (rough, chars/{CHARS_PER_TOKEN})",
        "Each file below starts with a line 'FILE: <relative path>'.",
        "",
        "FILE LIST",
    ]
    lines += [f"- {rel}  (~{tok:,} tokens)" for rel, _, tok in included]
    if skipped:
        lines += ["", "SKIPPED (not included)"]
        lines += [f"- {rel}  [{why}]" for rel, why in skipped]
    lines.append("")

    for rel, text, _ in included:
        lines += [RULE, f"FILE: {rel}", RULE, text.rstrip("\n"), ""]
    bundle = "\n".join(lines) + "\n"
    out_path.write_text(bundle, encoding="utf-8")

    print(f"Wrote {out_path}")
    print(f"  {len(included)} files, ~{total:,} estimated tokens, {len(bundle)/1024:.0f} KB, {len(skipped)} skipped")
    if total > args.max_tokens:
        print(f"WARNING: over the {args.max_tokens:,}-token budget. Largest files:", file=sys.stderr)
        for rel, _, tok in sorted(included, key=lambda f: -f[2])[:5]:
            print(f"  ~{tok:,}  {rel}   (try --exclude '{rel}')", file=sys.stderr)
    if args.copy:
        try:
            subprocess.run(["pbcopy"], input=bundle.encode("utf-8"), check=True)
            print("  copied to clipboard")
        except (OSError, subprocess.CalledProcessError):
            print("  --copy failed (pbcopy not available); use the file instead", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
