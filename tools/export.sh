#!/usr/bin/env bash
cd /project
mkdir -p build/web build/windows
godot --headless --path /project --import > tools/import.log 2>&1
echo "--- web ---"
godot --headless --path /project --export-release "Web" /project/build/web/index.html > tools/export_web.log 2>&1
echo "web exit=$?"
grep -v -E 'fontconfig|get_system_font_path' tools/export_web.log | tail -n 12
echo "--- windows ---"
godot --headless --path /project --export-release "Windows Desktop" /project/build/windows/LifeInArena.exe > tools/export_win.log 2>&1
echo "win exit=$?"
grep -v -E 'fontconfig|get_system_font_path' tools/export_win.log | tail -n 12
echo "--- files ---"
ls -la build/web build/windows
