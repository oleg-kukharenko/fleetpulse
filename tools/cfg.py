#!/usr/bin/env python3
"""Print one value of a YAML file for shell scripts.

    cfg.py FILE KEY.PATH

A scalar is printed as is, a list one item per line. A missing key is an
error (exit 1): scripts have no built-in defaults.
"""
import sys

import yaml


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    path, key = sys.argv[1], sys.argv[2]
    with open(path, encoding="utf-8") as f:
        node = yaml.safe_load(f)
    for part in key.split("."):
        if not isinstance(node, dict) or part not in node:
            print(f"{path}: key {key} is not set", file=sys.stderr)
            return 1
        node = node[part]
    if isinstance(node, dict):
        print(f"{path}: {key} is a section, not a value", file=sys.stderr)
        return 1
    for item in node if isinstance(node, list) else [node]:
        print(item)
    return 0


if __name__ == "__main__":
    sys.exit(main())
