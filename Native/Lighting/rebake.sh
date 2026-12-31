#!/usr/bin/env bash
# Run from the repository root with Godot 4.7, a C++ compiler and Embree 4.
set -eu
export BAKE_DIR="$(mktemp -d)"
trap 'rm -rf -- "$BAKE_DIR"' EXIT
g++ -O3 -fopenmp Native/Lighting/bake.cpp -lembree4 -o "$BAKE_DIR/light"
godot --headless --script res://Scripts/Tools/PrepareStationBake.gd
godot --headless --script Native/Lighting/atlas.gd
(cd "$BAKE_DIR" && OMP_NUM_THREADS=6 ./light)
godot --audio-driver Dummy --minimized --script Native/Lighting/atlas.gd -- save
