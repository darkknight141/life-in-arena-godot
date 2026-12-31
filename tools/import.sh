#!/usr/bin/env bash
cd /project
godot --headless --path /project --import 2>&1 | tail -n 60
