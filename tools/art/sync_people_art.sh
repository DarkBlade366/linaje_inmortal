#!/usr/bin/env bash
# Copies what the game needs to draw its people into assets/, so it ships in
# the APK: the generator's pack (art_bases/generador/paquete_nuevo, kept out of
# git) to assets/people, its curation and palette next to it, and the two
# Quaternius animation libraries to assets/animations.
#
# The files are kept as they are (importer "keep"): the game reads the .glb,
# .webp and .json itself, the same way on this machine and on a phone.
# On this machine the game still prefers art_bases/ and tools/ when they are
# there (the freshest); the copies are what an exported game finds.
# Run it after the generator's pack changes, and always before exporting.
set -euo pipefail
cd "$(dirname "$0")/../.."
pack=art_bases/generador/paquete_nuevo
cloth=tools/prototypes/cloth
ual1="art_bases/quaternius/ual1/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb"
ual2="art_bases/quaternius/ual2/Universal Animation Library 2[Standard]/Unreal-Godot/UAL2_Standard.glb"
for need in "$pack/hombre" "$cloth/curation.json" "$cloth/palette.json" "$ual1" "$ual2"; do
	[ -e "$need" ] || { echo "missing $need"; exit 1; }
done

# Kept as they are, never imported into something else.
keep() {
	local file
	while IFS= read -r -d '' file; do
		[ -f "$file.import" ] || printf '[remap]\n\nimporter="keep"\n' > "$file.import"
	done < <(find "$1" -type f \( -name '*.glb' -o -name '*.webp' -o -name '*.png' \) -print0)
}

mkdir -p assets/people assets/animations
# The pack's own files only: the cover logs stay behind; .import files made
# here are kept.
rsync -a --delete --exclude '*.log' --exclude '*.import' "$pack/" assets/people/
cp -u "$cloth/curation.json" "$cloth/palette.json" assets/people/
cp -u "$ual1" assets/animations/UAL1_Standard.glb
cp -u "$ual2" assets/animations/UAL2_Standard.glb
# On a phone a person is small: no picture above 1024 px (the source keeps
# its own).
python3 tools/art/slim_people.py assets/people
keep assets/people
keep assets/animations
# Stale .import files of pieces gone from the pack.
find assets/people -name '*.import' -print0 | while IFS= read -r -d '' imp; do
	[ -e "${imp%.import}" ] || rm "$imp"
done
echo "assets/people: $(find assets/people -name '*.glb' | wc -l) models, $(du -sh assets/people | cut -f1); assets/animations: $(du -sh assets/animations | cut -f1)"
