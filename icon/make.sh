#!/bin/bash
# Rebuilds AppIcon.icns and Document.icns from draw.swift.
set -euo pipefail
cd "$(dirname "$0")"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
swiftc -o "$tmp/draw" draw.swift
"$tmp/draw" "$tmp"
for n in AppIcon Document; do iconutil -c icns -o "$n.icns" "$tmp/$n.iconset"; done
[ -z "${1:-}" ] || cp -R "$tmp"/*.iconset "$1"
