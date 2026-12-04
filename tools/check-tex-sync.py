#!/usr/bin/env python3
"""check-tex-sync.py --- report drift between svg/src/tex and eikonal.math.

svg vendors a port of the typesetting engine so it can be published on its own.
The copy is deliberate, but it used to be maintained by "remember to re-copy
and rename the package"; this probe makes the divergence visible.

Usage:
    python3 tools/check-tex-sync.py                 # report every file
    python3 tools/check-tex-sync.py --strict        # non-zero on unexpected drift
    python3 tools/check-tex-sync.py --upstream DIR  # other typesetting checkout

--strict treats the files listed in INTENTIONAL_DIFFS as expected divergence
and returns non-zero for any other changed file.  The list is intentionally
small; when a change belongs in svg, add it here with a reason instead of
letting the next sync silently overwrite it.
"""

import argparse
import difflib
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SVG = HERE.parent
DEFAULT_UPSTREAM = SVG.parent / "eikonal.math" / "typesetting"

# These carry svg-specific behaviour documented in src/tex/README.md; their
# differences are expected.  Everything else should match after normalization.
INTENTIONAL_DIFFS = {
    "render.lisp": "svg font fallback and extra glyph outlines",
    "mlist.lisp": "make-matrix grid extension and radical index placement",
    "package.lisp": "vendored package name/header (svg-tex)",
    "node.lisp": "svg radical index extension (n-index)",
    "math-mode.lisp": "svg stores the radical index in n-index",
    "math-tree.lisp": "svg stores the radical index in n-index",
}

PACKAGE = re.compile(r"\(in-package\s+#?:?(?:svg-tex|eikonal\.math\.typesetting)\)")


def normalize(text):
    text = PACKAGE.sub("(in-package :TYPESETTING)", text)
    # Ignore blank-line and trailing-space churn; keep code and comments.
    return "\n".join(line.rstrip() for line in text.splitlines())


def main(argv=None):
    parser = argparse.ArgumentParser(description="svg vendored TeX drift probe")
    parser.add_argument("--upstream", default=str(DEFAULT_UPSTREAM))
    parser.add_argument("--strict", action="store_true")
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args(argv)

    upstream = Path(args.upstream).resolve()
    if not upstream.is_dir():
        print(f"?? upstream typesetting not found: {upstream}")
        return 2

    vendored = sorted((SVG / "src" / "tex").glob("*.lisp"))
    if not vendored:
        print("?? no vendored src/tex/*.lisp")
        return 2

    unexpected = 0
    intentional = 0
    missing = 0
    for path in vendored:
        source = upstream / path.name
        if not source.is_file():
            print(f"MISSING {path.name}: not in {upstream}")
            missing += 1
            continue
        left = normalize(path.read_text(encoding="utf-8", errors="replace"))
        right = normalize(source.read_text(encoding="utf-8", errors="replace"))
        if left == right:
            if args.verbose:
                print(f"SAME  {path.name}")
            continue
        diff = list(difflib.unified_diff(
            right.splitlines(), left.splitlines(),
            fromfile=f"upstream/{path.name}", tofile=f"svg/{path.name}", lineterm=""))
        reason = INTENTIONAL_DIFFS.get(path.name)
        if reason:
            intentional += 1
            print(f"EXPECTED {path.name}: {reason} ({len(diff)} diff lines)")
        else:
            unexpected += 1
            print(f"DIFF {path.name}: {len(diff)} diff lines")
        if args.verbose:
            print("\n".join(diff[:80]))

    print(f"@@@ svg-tex: {len(vendored)} files, {intentional} expected, "
          f"{unexpected} unexpected, {missing} missing")
    if missing:
        return 2
    if args.strict and unexpected:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
