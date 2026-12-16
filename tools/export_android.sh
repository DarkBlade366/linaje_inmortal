#!/usr/bin/env bash
# Builds the Android APK (debug, signed with the machine's debug key) at
# build/linaje-inmortal-v<version>.apk, after bringing the shipped art up to
# date: the valley's models (sync_valley_art.sh) and the people's pack and
# animations (sync_people_art.sh, which also slims them), when their sources
# are on this machine. Then checks, from inside the exported pack, that
# everything is found.
#
# The version is application/config/version in project.godot (x.y.z):
# the last number for fixes, the middle one for something new, the first for
# a release. Android's version code follows it (x*10000 + y*100 + z), so a
# newer APK installs over an older one. The APKs of past versions are kept.
#   tools/export_android.sh                  build this version again
#   tools/export_android.sh --bump patch     0.1.0 -> 0.1.1, then build
#   tools/export_android.sh --bump minor     0.1.3 -> 0.2.0, then build
#   tools/export_android.sh --bump major     0.4.2 -> 1.0.0, then build
#   ... --install                            and install it on the phone (adb)
set -euo pipefail
cd "$(dirname "$0")/.."
bump=""
install=0
while [ $# -gt 0 ]; do
	case "$1" in
		--bump) bump="$2"; shift 2 ;;
		--install) install=1; shift ;;
		*) echo "unknown: $1"; exit 1 ;;
	esac
done
version=$(sed -n 's/^config\/version="\([0-9]*\.[0-9]*\.[0-9]*\)"$/\1/p' project.godot)
[ -n "$version" ] || { echo "project.godot has no x.y.z version"; exit 1; }
IFS=. read -r major minor patch <<< "$version"
case "$bump" in
	"") ;;
	patch) patch=$((patch + 1)) ;;
	minor) minor=$((minor + 1)); patch=0 ;;
	major) major=$((major + 1)); minor=0; patch=0 ;;
	*) echo "--bump patch, minor or major"; exit 1 ;;
esac
version="$major.$minor.$patch"
code=$((major * 10000 + minor * 100 + patch))
sed -i "s/^config\/version=\".*\"$/config\/version=\"$version\"/" project.godot
sed -i "s/^version\/code=.*/version\/code=$code/; s/^version\/name=.*/version\/name=\"$version\"/" export_presets.cfg

[ -d art_bases/map/built ] && tools/art/sync_valley_art.sh
[ -d art_bases/generador/paquete_nuevo ] && tools/art/sync_people_art.sh
mkdir -p build/linux
nice timeout 600 godot --headless --audio-driver Dummy --path . --import >/dev/null 2>&1
# The same pack for this machine, to check it before it goes to the phone.
nice timeout 600 godot --headless --path . --export-pack "Linux" build/linux/linaje-inmortal.pck >/dev/null 2>&1
(cd build && timeout 300 godot --headless --audio-driver Dummy --main-pack linux/linaje-inmortal.pck -s res://tools/art/check_shipped_art.gd 2>/dev/null | grep "SHIPPED ART")
apk="build/linaje-inmortal-v$version.apk"
rm -f "$apk"
nice timeout 600 godot --headless --path . --export-debug "Android" "$apk" 2>&1 | grep -E "^ERROR" -A2 || true
[ -f "$apk" ] || { echo "no APK"; exit 1; }
echo "$apk: $(du -h "$apk" | cut -f1) (version $version, code $code)"
if [ "$install" = 1 ]; then
	adb install -r "$apk"
fi
