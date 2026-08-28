#!/usr/bin/env python3
"""Regenerate the provider-mark provenance manifest and Swift geometry.

Left draws trademarks it does not own, so the geometry it draws has to be
the geometry the vendor publishes. That means the vendored SVG is the source of
truth and everything downstream is derived from it — never retyped.

Usage:

    python3 scripts/vendor-provider-marks.py            # rewrite from assets
    python3 scripts/vendor-provider-marks.py --check    # fail if stale

Refreshing an asset is a three-step job: replace the SVG in
Assets/provider-marks/ with fresh first-party bytes, update `retrievedAt` and
`sourceURL` in SOURCES below, then run this. `ProviderMarkProvenanceTests`
holds the result, and the committed silhouette fingerprint in the generated
Swift file has to be refreshed by hand from the test's failure output — that
step is deliberate, because a changed fingerprint means the mark on screen
changed and somebody should look at it.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = ROOT / "Assets" / "provider-marks"
MANIFEST = ASSETS / "PROVENANCE.json"
GEOMETRY = ROOT / "Sources" / "LeftCore" / "ProviderMarkGeometry.swift"

# Retrieval is recorded per source, not inferred: the URL a file came from is
# not recoverable from its bytes, and it is the whole basis of the licence claim.
SOURCES = {
    "claude": {
        "file": "claude-ai-favicon.svg",
        "sourceURL": "https://claude.ai/favicon.svg",
        "corroboratingURL": (
            "https://assets-proxy.anthropic.com/claude-ai/v2/assets/v1/"
            "cd02a42d9-Vq_H3mgS.svg"
        ),
        "vendor": "Anthropic PBC",
        "markName": "Claude",
        "officialFill": "#D97757",
        "officialFillDark": "#D97757",
        "retrievedAt": "2026-07-28T12:06:07Z",
    },
    "gpt": {
        "file": "chatgpt-com-favicon.svg",
        "sourceURL": "https://chatgpt.com/cdn/assets/favicon-l4nq08hd.svg",
        "corroboratingURL": "https://chatgpt.com/",
        "vendor": "OpenAI OpCo, LLC",
        "markName": "ChatGPT",
        "officialFill": "#000000",
        "officialFillDark": "#FFFFFF",
        "retrievedAt": "2026-07-28T12:06:07Z",
    },
    "grok": {
        "file": "grok-com-favicon.svg",
        "sourceURL": "https://grok.com/images/favicon.svg",
        "corroboratingURL": "https://grok.com/",
        "vendor": "X.AI LLC",
        "markName": "Grok",
        "officialFill": "#FCFCFC",
        "officialFillDark": "#FCFCFC",
        "retrievedAt": "2026-08-19T22:39:59Z",
        # The favicon is a Figma plate: rounded square plus two white blades.
        # The mark is the unmasked official-colour paths, not the plate or the
        # masked hairline that only exists to anti-alias the 512px icon.
        "pathFill": "#FCFCFC",
    },
}

SWIFT_HEADER = '''import CoreGraphics

/// The provider marks, as their vendors publish them.
///
/// **Generated. Do not hand-edit.** `scripts/vendor-provider-marks.py` derives
/// this file from the SVGs in `Assets/provider-marks/`, which are the bytes
/// retrieved from the vendors' own sites. `Assets/provider-marks/PROVENANCE.json`
/// records where each came from, when, and its hash;
/// `docs/provider-marks.md` records the trademark terms we are relying on.
///
/// `ProviderMarkProvenanceTests` compares these strings to the asset files byte
/// for byte, so a redrawn curve is a test failure rather than a thing nobody
/// notices until the captain does.
///
/// The path data is split across lines only to keep the source readable; the
/// pieces concatenate to the vendor's selected `d` attribute(s) exactly, and
/// the tests assert precisely that.
public enum ProviderMarkGeometry {
  public struct Mark: Sendable {
    /// The vendor's `d` attribute, verbatim. Multiple mark paths are
    /// concatenated in document order.
    public let pathData: String
    /// The vendor's `viewBox`, verbatim.
    public let viewBox: String
    /// How many `moveto`s the artwork has. A dropped piece is a hole.
    public let subpathCount: Int
    /// The vendor's own fill for a light background, and for a dark one.
    /// `nil` where the asset does not declare one.
    public let officialFill: String
    public let officialFillDark: String
    /// A 32x32 one-bit print of the rendered mark, as hex. The drift gate.
    public let silhouettePrint: String

    /// The artwork's own canvas, from the `viewBox`.
    public var canvas: CGRect {
      let parts = viewBox.split(separator: " ").compactMap {
        Double($0)
      }
      guard parts.count == 4 else {
        return .zero
      }
      return CGRect(
        x: parts[0],
        y: parts[1],
        width: parts[2],
        height: parts[3]
      )
    }
  }

  public static func forMark(_ mark: ProviderMark) -> Mark {
    switch mark {
    case .claude:
      return claude
    case .gpt:
      return gpt
    case .grok:
      return grok
    }
  }
'''


def chunk_path_data(d: str, width: int = 60) -> list[str]:
    """Split at command letters so the source reads like path source.

    Concatenating the result reproduces `d` byte for byte; that is the property
    the tests check, so the split points themselves carry no meaning beyond
    keeping lines short.
    """
    pieces = re.findall(r"[A-Za-z][^A-Za-z]*", d)
    if "".join(pieces) != d:
        raise SystemExit("path data did not survive the split")
    lines: list[str] = []
    current = ""
    for piece in pieces:
        if current and len(current) + len(piece) > width:
            lines.append(current)
            current = piece
        else:
            current += piece
    if current:
        lines.append(current)
    return lines


def swift_literal(lines: list[str], indent: str) -> str:
    escaped = [line.replace("\\", "\\\\").replace('"', '\\"') for line in lines]
    return ("\n" + indent + "+ ").join(f'"{line}"' for line in escaped)


def read_asset(name: str) -> tuple[str, bytes]:
    path = ASSETS / name
    data = path.read_bytes()
    return data.decode("utf-8"), data


def extract(
    svg: str, path_fill: str | None = None
) -> tuple[str, str, int]:
    """Return the mark's path data, viewBox, and moveto count.

    A single-path favicon is taken as written. A plated favicon (Grok) names
    the mark fill; unmasked paths of that fill are concatenated in document
    order so the compiled `d` is still the vendor's curves, not a redrawing.
    """
    if path_fill:
        selected: list[str] = []
        for match in re.finditer(r"<path\b([^>]*)>", svg):
            attrs = match.group(1)
            if f'fill="{path_fill}"' not in attrs:
                continue
            if re.search(r"\bmask=", attrs):
                continue
            data = re.search(r'd="([^"]+)"', attrs)
            if not data:
                raise SystemExit("a selected mark path is missing d")
            selected.append(data.group(1))
        if not selected:
            raise SystemExit(f"no unmasked paths with fill {path_fill}")
        path_data = "".join(selected)
    else:
        paths = re.findall(r'd="([^"]+)"', svg)
        if len(paths) != 1:
            raise SystemExit("a mark asset must hold exactly one path")
        path_data = paths[0]
    view_box = re.search(r'viewBox="([^"]+)"', svg)
    if not view_box:
        raise SystemExit("a mark asset must declare a viewBox")
    subpaths = len(re.findall(r"[Mm]", path_data))
    return path_data, view_box.group(1), subpaths


def existing_prints() -> dict[str, str]:
    """Keep the committed fingerprints; regenerating must not silence the gate.

    The fingerprint is the one value here that cannot be derived from the asset
    — it is what the renderer actually produced — so regeneration carries it
    forward rather than blanking it. Refreshing it is a deliberate, manual act.
    """
    if not GEOMETRY.exists():
        return {}
    text = GEOMETRY.read_text()
    found = {}
    for key, block in re.findall(
        r"// silhouette:(\w+)\n\s*silhouettePrint:\n(.*?)\n  \)", text, re.S
    ):
        found[key] = "".join(re.findall(r'"([0-9a-f]*)"', block))
    return found


def build() -> tuple[dict, str]:
    manifest: dict = {
        "note": (
            "Third-party trademarks, retrieved from their owners' own sites "
            "and used nominatively to identify the provider whose allowance "
            "is displayed. See docs/provider-marks.md."
        ),
        "retrievedAt": max(source["retrievedAt"] for source in SOURCES.values()),
        "assets": {},
    }
    prints = existing_prints()
    bodies: list[str] = []

    for key, source in SOURCES.items():
        svg, raw = read_asset(source["file"])
        d, view_box, subpaths = extract(svg, source.get("pathFill"))
        manifest["assets"][key] = {
            "file": source["file"],
            "markName": source["markName"],
            "vendor": source["vendor"],
            "sourceURL": source["sourceURL"],
            "corroboratingURL": source["corroboratingURL"],
            "retrievedAt": source["retrievedAt"],
            "sha256": hashlib.sha256(raw).hexdigest(),
            "byteCount": len(raw),
            "viewBox": view_box,
            "subpathCount": subpaths,
            "pathDataSHA256": hashlib.sha256(d.encode()).hexdigest(),
            "officialFill": source["officialFill"],
            "officialFillDark": source["officialFillDark"],
        }
        literal = swift_literal(chunk_path_data(d), "      ")
        fingerprint = prints.get(key, "")
        print_literal = swift_literal(
            [fingerprint[at : at + 64] for at in range(0, len(fingerprint), 64)]
            or [""],
            "      ",
        )
        bodies.append(
            f"""
  /// {source['markName']}, by {source['vendor']}.
  /// Source: {source['sourceURL']}
  /// Retrieved {source['retrievedAt']}; sha256 {hashlib.sha256(raw).hexdigest()}
  public static let {key} = Mark(
    pathData:
      {literal},
    viewBox: "{view_box}",
    subpathCount: {subpaths},
    officialFill: "{source['officialFill']}",
    officialFillDark: "{source['officialFillDark']}",
    // silhouette:{key}
    silhouettePrint:
      {print_literal}
  )
"""
        )

    return manifest, SWIFT_HEADER + "".join(bodies) + "}\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()

    manifest, swift = build()
    manifest_text = json.dumps(manifest, indent=2) + "\n"

    if args.check:
        stale = []
        if not MANIFEST.exists() or MANIFEST.read_text() != manifest_text:
            stale.append(str(MANIFEST.relative_to(ROOT)))
        if not GEOMETRY.exists() or GEOMETRY.read_text() != swift:
            stale.append(str(GEOMETRY.relative_to(ROOT)))
        if stale:
            print(
                "error: stale, rerun scripts/vendor-provider-marks.py: "
                + ", ".join(stale),
                file=sys.stderr,
            )
            return 1
        return 0

    MANIFEST.write_text(manifest_text)
    GEOMETRY.write_text(swift)
    print(f"wrote {MANIFEST.relative_to(ROOT)} and {GEOMETRY.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
