#!/usr/bin/env bash
# Copies the valley's built models and textures (art_bases/map/built, kept
# out of git) into assets/valley/, where Godot imports them once: the game
# then reads them ready (compressed textures with mipmaps, binary scenes)
# instead of decoding the .glb and .png files each time it opens.
# Run it after building a model again, then open the editor or run
#   godot --headless --path . --import
set -euo pipefail
cd "$(dirname "$0")/../.."
src=art_bases/map/built
dst=assets/valley
[ -d "$src" ] || { echo "no $src here"; exit 1; }
mkdir -p "$dst/textures"
cp -u "$src"/*.glb "$dst"/
for png in "$src"/textures/*.png; do
	name=$(basename "$png")
	cp -u "$png" "$dst/textures/$name"
	imp="$dst/textures/$name.import"
	normal=0
	[[ "$name" == *_n.png ]] && normal=1
	# Only the settings that matter; Godot fills in the rest when it imports.
	if [ ! -f "$imp" ]; then
		printf '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/normal_map=%s\nmipmaps/generate=true\ndetect_3d/compress_to=0\n' "$normal" > "$imp"
	fi
done
echo "copied $(ls "$dst"/*.glb | wc -l) models and $(ls "$dst"/textures/*.png | wc -l) textures to $dst"
