#!/usr/bin/env python3
"""Print one value of a YAML file for shell scripts.

    cfg.py FILE KEY.PATH

A scalar is printed as is, a list one item per line, a mapping of scalars
one "key=value" per line. A path step "*" walks every item of a list
(e.g. plugins.*.out). A missing key is an error (exit 1): scripts have no
built-in defaults.
"""
import sys

import yaml


def walk(node, parts, path, key):
    if not parts:
        return [node]
    part, rest = parts[0], parts[1:]
    if part == "*":
        if not isinstance(node, list):
            raise KeyError(f"{path}: {key}: '*' needs a list")
        out = []
        for item in node:
            out.extend(walk(item, rest, path, key))
        return out
    if not isinstance(node, dict) or part not in node:
        raise KeyError(f"{path}: key {key} is not set")
    return walk(node[part], rest, path, key)


def emit(value, path, key):
    if isinstance(value, dict):
        for k, v in value.items():
            if isinstance(v, (dict, list)):
                raise KeyError(f"{path}: {key}.{k} is not a scalar")
            print(f"{k}={v}")
    elif isinstance(value, list):
        for item in value:
            print(item)
    else:
        print(value)


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    path, key = sys.argv[1], sys.argv[2]
    with open(path, encoding="utf-8") as f:
        root = yaml.safe_load(f)
    try:
        for value in walk(root, key.split("."), path, key):
            emit(value, path, key)
    except KeyError as e:
        print(e.args[0], file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
