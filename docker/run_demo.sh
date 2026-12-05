#!/bin/bash
# Headless LIRS-WCT demo: image -> DAE (console tool + Blender), geometry check, Gazebo spawn test.
set -u
EX=/opt/lirs-wct/example
OUT=${OUT:-/tmp/lirs_out}
CHECK="python3 /opt/lirs-wct/src/docker/check_dae.py"
FAIL=0
rm -rf "$OUT"; mkdir -p "$OUT"

# expected W H max-gray of the image as the tool sees it (resize >670px to fit 650, optional negate)
img_stats() {  # file negate(0/1)
    local resize="" neg=""
    read w h < <(identify -format "%w %h" "$1[0]")
    if [ "$w" -gt 670 ] && [ "$h" -gt 670 ]; then resize="-resize 650x650"; fi
    [ "$2" = 1 ] && neg="-negate"
    convert "$1[0]" $resize $neg -colorspace gray -format "%w %h %[fx:round(maxima*255)]" info:
}

convert_case() {  # name image negate z l texture
    local name=$1 img=$2 neg=$3 z=$4 l=$5 tex=$6 flag=""
    [ "$neg" = 1 ] && flag="-c"
    echo "================ $name: $(basename "$img") (z=$z l=$l negate=$neg) ================"
    mkdir -p "$OUT/$name"
    ( cd /opt/lirs-wct/release && \
      ./lirs_wct_console -i "$img" -o "$name" -f "$OUT/$name" -t "$tex" -k -z "$z" -l "$l" $flag ) 2>&1 \
      | grep -v -E "^(Width|Erased)" | tail -n 20
    if [ ! -s "$OUT/$name/$name.dae" ]; then echo "[demo] $name: no DAE produced"; FAIL=1; return; fi
    ls -la "$OUT/$name"
    read W H M < <(img_stats "$img" "$neg")
    $CHECK "$OUT/$name/$name.dae" "$W" "$H" "$l" "$z" "$M" | tee "$OUT/$name/check.txt"
    [ "${PIPESTATUS[0]}" = 0 ] || FAIL=1
}

# 1) README example: PNG heightmap -> textured DAE
convert_case map4 $EX/map4.png 0 0.15 0.05 $EX/texture3.jpg
# 2) Maze (black walls on white) with colour inverse
convert_case labyrinth2 $EX/labyrinth2.png 1 0.01 0.05 $EX/texture8.jpg
# 3) JPG heightmap
convert_case map6 $EX/map6.jpg 0 0.1 0.1 $EX/texture5.jpg

# 4) README PNG -> STL, then STL -> DAE
echo "================ map1: PNG -> STL -> DAE ================"
( cd /opt/lirs-wct/release && \
  ./lirs_wct_console -i $EX/map1.png -o map1 -f $OUT/stl -p -z 0.15 && \
  ./lirs_wct_console -i $OUT/stl/map1.stl -o map1_from_stl -f $OUT/stl2dae -t $EX/texture8.jpg -s -z 0.15 -l 0.05 ) 2>&1 \
  | grep -v -E "^(Width|Erased)" | tail -n 12
if [ -s $OUT/stl/map1.stl ] && [ -s $OUT/stl2dae/map1_from_stl.dae ]; then
    ls -la $OUT/stl $OUT/stl2dae
    $CHECK $OUT/stl2dae/map1_from_stl.dae 257 257 0.05 0.15 255 || FAIL=1
else
    echo "[demo] STL path failed"; FAIL=1
fi

# 5) Gazebo: load generated_world.world headless, check model, drop a ball on the mesh
echo "================ Gazebo 9 (gzserver, headless) ================"
WORLD=$OUT/map4/generated_world.world
cat "$WORLD"; echo
gzserver --verbose "$WORLD" > $OUT/gzserver.log 2>&1 &
GZPID=$!
ok_model=0
for i in $(seq 1 60); do
    if gz model -m my_mesh -i 2>/dev/null | grep -q 'name: "my_mesh"'; then ok_model=1; break; fi
    sleep 1
done
if [ $ok_model = 1 ]; then
    echo "[demo] gazebo: model my_mesh loaded (after ${i}s)"
    cat > $OUT/ball.sdf <<'SDF'
<?xml version="1.0"?>
<sdf version="1.6"><model name="ball"><link name="l">
  <inertial><mass>1</mass><inertia><ixx>0.004</ixx><iyy>0.004</iyy><izz>0.004</izz></inertia></inertial>
  <collision name="c"><geometry><sphere><radius>0.1</radius></sphere></geometry></collision>
  <visual name="v"><geometry><sphere><radius>0.1</radius></sphere></geometry></visual>
</link></model></sdf>
SDF
    # drop above the centre of the mesh footprint (from check_dae.py; map4 is 12.8 m square)
    read CX CY < <(awk '/center_xy/{print $3, $4}' $OUT/map4/check.txt)
    gz model -m ball -f $OUT/ball.sdf -x "$CX" -y "$CY" -z 5
    getz() { gz model -m ball -i 2>/dev/null | awk '/position/{f=1} f&&/z:/{print $2; exit}'; }
    sleep 6; z1=$(getz); sleep 2; z2=$(getz)
    echo "[demo] gazebo: ball dropped from z=5 at ($CX,$CY): z after 6s=$z1, after 8s=$z2"
    if python3 -c "import sys; a,b=float('$z1'),float('$z2'); sys.exit(0 if (0.05<a<4.5 and abs(a-b)<0.02) else 1)"; then
        echo "[demo] gazebo: ball rests on the mesh -> mesh collision OK"
    else
        echo "[demo] gazebo: ball did not come to rest on the mesh"; FAIL=1
    fi
else
    echo "[demo] gazebo: model my_mesh not found"; tail -n 30 $OUT/gzserver.log; FAIL=1
fi
grep -i -E "error|warn" $OUT/gzserver.log | head -n 10
kill $GZPID 2>/dev/null; wait $GZPID 2>/dev/null

if [ $FAIL = 0 ]; then echo "[demo] RESULT: PASS"; else echo "[demo] RESULT: FAIL"; fi
exit $FAIL
