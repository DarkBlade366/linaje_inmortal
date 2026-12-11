#!/bin/bash
# run.sh <garment.glb> <color> <anims...> : runs the cloth test and builds the two sheets
S=${SCRATCH:?set SCRATCH to a work folder}; G=$1; C=$2; shift 2
cd ~/WorkSpace/Personal/LinajeInmortal; Q="$PWD/art_bases/quaternius"; rm -f $S/cloth/f1/*
timeout 580 godot --path . --fixed-fps 30 -s $PWD/tools/prototypes/cloth/cloth_test.gd -- ${BODY:-$S/vroid/hombredesnudo.glb} $G "$Q/ual1/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb" "$Q/ual2/Universal Animation Library 2[Standard]/Unreal-Godot/UAL2_Standard.glb" $S/cloth/f1 "$C" "$@" 2>&1 | grep -E "SCRIPT ERROR|hidden|REPORT" | sed 's/{.*//'
cd $S/cloth/f1 && python3 -I - "$@" <<'PY'
import sys, glob
from PIL import Image
anims=[a.split(':')[1] for a in sys.argv[1:]]
rows=[]
for a in anims:
  fs=sorted(glob.glob(a+'_*.png')); n=len(fs)
  if not n: continue
  pick=[fs[int(k*(n-1)/4)] for k in range(5)]
  rows.append([Image.open(f).convert('RGB').crop((120,40,600,700)).resize((192,264)) for f in pick])
for half in range((len(rows)+4)//5):
  rr=rows[half*5:(half+1)*5]
  o=Image.new('RGB',(192*5,264*len(rr)),'white')
  for r,row in enumerate(rr):
    for c,im in enumerate(row): o.paste(im,(c*192,r*264))
  o.save('../moves_%d.png'%half)
PY
