#!/usr/bin/env python3
"""Fold independently owned asset fragments into the core-loop registry."""

import argparse
import json
import os
from pathlib import Path
import re
import sys
import tempfile

# The registry is public. A row names the tool, the prompt and the licence, never the account behind them.
ACCOUNT = re.compile(
    r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}"
    r"|\b(?:free|paid|pro|premium)\b(?: \w+)? (?:account|plan|subscription)\b"
    r"|\b(?:workspace|task|account)[ _]?id\b|\b\d+ (?:\w+ )?credits\b",
    re.IGNORECASE)


def asset_id(row):
    if not isinstance(row, dict):
        raise ValueError("asset row must be an object")
    identity = row.get("id", row.get("path"))
    if not isinstance(identity, str) or not identity:
        raise ValueError("asset row needs a nonempty id or path")
    return identity


def read_document(path):
    with path.open(encoding="utf-8") as source:
        document = json.load(source)
    if not isinstance(document, dict) or not isinstance(document.get("assets"), list):
        raise ValueError(f"{path.name}: expected an object with an assets array")
    return document


def only_in_the_list(folded, row):
    """What somebody wrote into registry.json alone. A fold would lose it without a word."""
    return sorted(key for key in folded if key not in row)


def fold(root, check=False):
    registry = root / "assets/registry.json"
    document = read_document(registry)
    previous = document.get("fragment_ids", [])
    if not isinstance(previous, list) or not all(isinstance(x, str) for x in previous):
        raise ValueError("registry fragment_ids must be an array of strings")
    rows = {}
    paths = set()

    def insert(row, owner, check_glb=False):
        identity = asset_id(row)
        if identity in rows:
            raise ValueError(f"duplicate id: {identity} ({owner})")
        resource = row.get("path")
        if not isinstance(resource, str) or not resource.startswith("res://assets/"):
            raise ValueError(f"{owner}: invalid asset path: {resource}")
        asset = (root / resource.removeprefix("res://")).resolve()
        if not asset.is_relative_to((root / "assets").resolve()):
            raise ValueError(f"{owner}: asset path escapes assets: {resource}")
        if resource in paths:
            raise ValueError(f"duplicate path: {resource} ({owner})")
        if check_glb and resource.lower().endswith(".glb") and not asset.is_file():
            raise ValueError(f"{owner}: GLB does not exist: {resource}")
        private = ACCOUNT.search(json.dumps(row, ensure_ascii=False))
        if private:
            raise ValueError(f"{owner}: {identity} tells of an account: {private.group()}")
        rows[identity] = row
        paths.add(resource)

    existing_ids = set()
    existing_paths = set()
    for row in document["assets"]:
        identity = asset_id(row)
        if identity in existing_ids:
            raise ValueError(f"duplicate id: {identity} (registry.json)")
        if row.get("path") in existing_paths:
            raise ValueError(f"duplicate path: {row.get('path')} (registry.json)")
        existing_ids.add(identity)
        existing_paths.add(row.get("path"))
        if identity not in previous:
            insert(row, "registry.json")
    fragment_ids = []
    before = {asset_id(row): row for row in document["assets"]}
    for fragment in sorted((root / "assets/registry.d").glob("*.json")):
        for row in read_document(fragment)["assets"]:
            # A check reads the lists alone. Some machines that run it have no models.
            insert(row, fragment.name, check_glb=not check)
            lost = only_in_the_list(before.get(asset_id(row), {}), row)
            if lost:
                raise ValueError(f"{asset_id(row)}: {', '.join(lost)} stands in registry.json only and would be lost. "
                                 f"Write it into {fragment.name}, or take it out of registry.json too")
            fragment_ids.append(asset_id(row))
    document["assets"] = sorted(rows.values(), key=lambda row: (row["path"], asset_id(row)))
    if fragment_ids:
        document["fragment_ids"] = sorted(fragment_ids)
    else:
        document.pop("fragment_ids", None)
    rendered = json.dumps(document, indent=1, ensure_ascii=False) + "\n"
    if registry.read_text(encoding="utf-8") != rendered:
        if check:
            changed = sorted(key for key in before.keys() | rows.keys() if before.get(key) != rows.get(key))
            raise ValueError(f"registry.json is not what the fragments say: {', '.join(changed[:8]) or 'its order'}. "
                             "Change the fragment, then fold")
        mode = registry.stat().st_mode & 0o777
        temporary = None
        try:
            with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=registry.parent,
                                             prefix=".registry-", delete=False) as output:
                temporary = Path(output.name)
                output.write(rendered)
            temporary.chmod(mode)
            os.replace(temporary, registry)
        finally:
            if temporary is not None and temporary.exists():
                temporary.unlink()
    return len(rows), len(fragment_ids)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parent.parent,
                        help="core-loop project root (defaults to this script's project)")
    parser.add_argument("--check", action="store_true", help="write nothing, fail where registry.json differs from its fragments")
    args = parser.parse_args()
    try:
        count, fragments = fold(args.root.resolve(), args.check)
    except (ValueError, OSError) as error:
        print(f"fold_registry: ERROR {error}", file=sys.stderr)
        return 1
    print(f"fold_registry: PASS ({count} assets, {fragments} fragment assets)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
