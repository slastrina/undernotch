#!/usr/bin/env bash
# tools/views.sh [view…]  Captures the views of a development build with tools/demo-items into pictures/views. Quit the installed copy first.
cd "$(dirname "$0")/.."
APP=build/dd/Build/Products/Debug/Undernotch.app/Contents/MacOS/Undernotch
cat > build/window.swift <<'S'
import AppKit
let l = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]], pid = Int(CommandLine.arguments[1])!
let w = l.filter { $0["kCGWindowOwnerPID"] as? Int == pid && [101, 0].contains($0["kCGWindowLayer"] as? Int) }
print(w.first?["kCGWindowNumber"] as? Int ?? 0)
S
swiftc -o build/window build/window.swift
build/demo 90 > /dev/null & DEMO=$!; sleep 1
for v in ${@:-shelf notch strip finder settings}; do
  "$APP" -welcomed YES -updateCheck NO --demo-only --show $v 2>/dev/null & P=$!
  sleep 7; for _ in 1 2 3 4 5 6; do W=$(build/window $P); [ "$W" != 0 ] && break; sleep 1; done
  screencapture -x -o -l"$W" pictures/views/$v.png || echo "no picture of $v"; kill $P; wait $P 2>/dev/null; sleep .5
done
kill $DEMO
