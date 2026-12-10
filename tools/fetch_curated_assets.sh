#!/usr/bin/env bash
set -euo pipefail

# KayKit Adventurers 1.0 is CC0. Pin the exact upstream revision.
REV="672074b73ba276876a19e8816ecdc5241817ab47"
BASE="https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/${REV}"
OUT="assets/models/curated"
mkdir -p "$OUT"

curl -fL --retry 6 --retry-delay 2 "$BASE/addons/kaykit_character_pack_adventures/Characters/gltf/Knight.glb" -o "$OUT/kaykit_knight.glb"
curl -fL --retry 6 --retry-delay 2 "$BASE/addons/kaykit_character_pack_adventures/Characters/gltf/Barbarian.glb" -o "$OUT/kaykit_barbarian.glb"
curl -fL --retry 6 --retry-delay 2 "$BASE/addons/kaykit_character_pack_adventures/Characters/gltf/Mage.glb" -o "$OUT/kaykit_mage.glb"
curl -fL --retry 6 --retry-delay 2 "$BASE/addons/kaykit_character_pack_adventures/Characters/gltf/Rogue.glb" -o "$OUT/kaykit_rogue.glb"
curl -fL --retry 6 --retry-delay 2 "$BASE/LICENSE.txt" -o "$OUT/KAYKIT_LICENSE.txt"

for model in knight barbarian mage rogue; do
  test -s "$OUT/kaykit_${model}.glb"
  size=$(wc -c < "$OUT/kaykit_${model}.glb")
  if [ "$size" -lt 1000000 ]; then
    echo "Curated ${model} GLB unexpectedly small: ${size} bytes" >&2
    exit 1
  fi
done
SIZE=$(wc -c < "$OUT/kaykit_knight.glb")
if [ "$SIZE" -lt 1000000 ]; then
  echo "Curated knight GLB unexpectedly small: ${SIZE} bytes" >&2
  exit 1
fi
grep -q "Creative Commons Zero" "$OUT/KAYKIT_LICENSE.txt"

# Keep the game and browser gallery copies byte-identical for asset validation.
for model in knight barbarian mage rogue; do
  cp "$OUT/kaykit_${model}.glb" "assets/models/malek/${model}.glb"
  if [ -d "preview/models/malek" ]; then
    cp "$OUT/kaykit_${model}.glb" "preview/models/malek/${model}.glb"
  fi
done

echo "CURATED_KAYKIT_CHARACTERS_READY knight=$SIZE revision=$REV"
