#!/usr/bin/env bash
cd /project
timeout 25 godot --headless --path /project -- --smoke > /project/tools/smoke.log 2>&1
echo "exit=$?"
grep -v -E 'fontconfig|get_system_font_path' /project/tools/smoke.log | tail -n 45
