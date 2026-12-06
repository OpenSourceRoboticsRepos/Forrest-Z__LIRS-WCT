---
venue: ICRA
year: 2020
repo: Forrest-Z__LIRS-WCT
url: https://github.com/Forrest-Z/LIRS-WCT
commit: c4f97f1
paper: "Automatic tool for Gazebo world construction: from a grayscale image to a 3D solid model"
languages: C++
ros: none
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, .dockerignore, docker/run_demo.sh, docker/check_dae.py
base_image: ubuntu:18.04
gpu_required: "no"
data: bundled
demo: lirs_wct_console converts 3 bundled images (map4.png README command, labyrinth2.png with inverse, map6.jpg) to textured DAE + map1.png PNG->STL->DAE; geometry checked; gzserver loads generated world and a dropped sphere rests on the mesh
run_command: docker build --progress=plain -t osrr/forrest-z__lirs-wct:demo . && docker run --rm --name osrr_lirswct osrr/forrest-z__lirs-wct:demo
result: success
result_detail: "4 DAEs produced (map4 264192 tris, bbox 12.8x12.8x1.963 m = 256px*0.05 x 0.05*(1+0.15*255), all 4 within 0.1% of expected); Gazebo 9 loads my_mesh, ball dropped from z=5 rests at z=1.10; [demo] RESULT: PASS"
fixes: "CMake 3.10 on bionic (no -S/-B, no --build -j: use -H/-B and -- -j); GUI .ui uses Qt>=5.12 stepType property, stripped in in-image copy to build with system Qt 5.9 instead of the beineri Qt 5.12 PPA; Blender 2.79b placed at <root>/ThirdParty/blender as the tool expects"
image_size: 1.84 GB
build_minutes: 4
work_minutes: 30
date: "2026-12-05"
---

## Summary

LIRS-WCT converts a grayscale image (heightmap or black/white maze) into a closed 3D solid mesh (STL or textured COLLADA DAE) and writes a Gazebo world that includes it as a static model. The console tool and the Qt GUI build on Ubuntu 18.04 in Docker. The headless demo ran the console tool on four bundled examples. Each produced mesh matches the expected size exactly: footprint = image pixels x scale, height = scale x (1 + zscale x max gray). Gazebo 9 (gzserver) loads the generated world, and a sphere dropped onto the mesh comes to rest on it, which shows the collision geometry works. Result: success.

## Repository

- C++11 console tool (`lirs_wct_console`): Boost.PO, Magick++ (preprocessing), stb_image + libtrix (heightmap to STL), Assimp (STL to DAE with UVs, texture and scale/rotation), then a Blender 2.79b `--background` round-trip (import and export collada), and `generated_world.world` (SDF 1.4).
- Qt5 GUI (`lirs_wct_gui`) that builds the console command line.
- `dependencies.sh` downloads Blender 2.79b (URL still alive, 143 MB) and installs Qt 5.12 from the beineri PPA on 16.04/18.04. No Docker files upstream, no ROS, no GPU, no neural networks.
- `example/`: grayscale maps, mazes, heightmaps and textures.

## Steps

1. Read the README, build scripts and sources. `main.cpp` looks for Blender at `<exe dir>/../ThirdParty/blender/blender`, so the image keeps that layout under `/opt/lirs-wct` (`release/` holds the binaries).
2. Wrote the `Dockerfile`: ubuntu:18.04, apt deps (eigen, assimp, magick++, boost, qtbase5-dev, Blender's X/GL runtime libraries, gazebo9, imagemagick, python3-numpy), and Blender 2.79b from download.blender.org.
3. Build errors, all fixed in the Dockerfile:
   - `CMake Error: The source directory "/tmp/b_console" does not exist`: CMake 3.10 has no `-S/-B`. Switched to `-H<src> -B<build>` (no space).
   - `cmake --build` rejects `-j` in 3.10. Used `-- -j$(nproc)`.
   - GUI: `ui_mainwindow.h: error: 'class QDoubleSpinBox' has no member named 'setStepType'`. The `.ui` file uses a Qt 5.12 property, and bionic has Qt 5.9. Deleted the two `stepType` property blocks (they only set the default value) with `sed` in the in-image copy. Upstream files are untouched.
   - The console tool compiled without changes.
4. Wrote `docker/check_dae.py`, a COLLADA parser. It counts vertices and triangles, applies the node transforms, converts the result to Z-up, and compares the bounding box with W·l, H·l and l·(1+z·max_gray). Wrote `docker/run_demo.sh` for the conversions, the checks and the Gazebo test.
5. First run problems:
   - The `identify`/`convert` CLI was missing. Added the `imagemagick` package.
   - The Gazebo ball was dropped at (6.4, -6.4) on the assumption of a Y-up mesh and fell forever. After the Blender round-trip the DAE is `Z_UP` with the footprint at positive y. The demo now takes the drop point from the bbox centre that check_dae.py prints. Second run: PASS.

## Result

```
================ map4: map4.png (z=0.15 l=0.05 negate=0) ================
Collada export to: /tmp/lirs_out/map4/map4.dae
Program returned normally, exit code: 0
Time elapsed = 3.94116seconds
-rw-r--r-- 1 root root 39736069 map4.dae
[check] /tmp/lirs_out/map4/map4.dae: up_axis=Z_UP geometries=1 vertices=792576 triangles=264192
[check]   extent=[12.8, 12.8, 1.963] expected=[12.8, 12.8, 1.963] rel_err=[0.0, 0.0, 0.0] -> OK
[check] /tmp/lirs_out/labyrinth2/labyrinth2.dae: up_axis=Z_UP geometries=1 vertices=610164 triangles=203388
[check]   extent=[11.3, 11.15, 0.178] expected=[11.3, 11.15, 0.178] rel_err=[0.0, 0.0, 0.0] -> OK
[check] /tmp/lirs_out/map6/map6.dae: up_axis=Z_UP geometries=1 vertices=202788 triangles=67596
[check]   extent=[12.9, 12.9, 2.428] expected=[12.9, 12.9, 2.43] rel_err=[0.0, 0.0, 0.001] -> OK
[check] /tmp/lirs_out/stl2dae/map1_from_stl.dae: up_axis=Z_UP geometries=1 vertices=798756 triangles=266252
[check]   extent=[12.85, 12.85, 1.963] expected=[12.85, 12.85, 1.963] rel_err=[0.0, 0.0, 0.0] -> OK
================ Gazebo 9 (gzserver, headless) ================
[demo] gazebo: model my_mesh loaded (after 1s)
[demo] gazebo: ball dropped from z=5 at (6.375,6.425): z after 6s=1.1025002955893521, after 8s=1.1025033050449236
[demo] gazebo: ball rests on the mesh -> mesh collision OK
[demo] RESULT: PASS
```

Triangle count for map4: 256·256·4 + 2048 = 264192. That is two top triangles per pixel, two bottom triangles per pixel, and side walls on the border, as in `heightmap.cpp`. The vertex count is 3 per triangle because Blender writes the mesh unindexed. The sphere (r = 0.1) rests at z = 1.10 over a terrain at about 1.0 m. With no ground plane in the world, it would fall forever if the mesh collision were missing (it did, in the misplaced first attempt).

## How to reproduce

```
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/Forrest-Z__LIRS-WCT.git
cd Forrest-Z__LIRS-WCT
docker build --progress=plain -t osrr/forrest-z__lirs-wct:demo .
docker run --rm --name osrr_lirswct osrr/forrest-z__lirs-wct:demo
# own image:
docker run --rm -v $PWD/out:/out osrr/forrest-z__lirs-wct:demo lirs_wct_console \
    -i /opt/lirs-wct/example/map2.png -o map2 -f /out -t /opt/lirs-wct/example/texture3.jpg -k -z 0.15 -l 0.05
```
Build logs are in /data/ecervera/replication_scratch/Forrest-Z__LIRS-WCT (build*.log, run1.log, run2.log).

## Limitations / notes

- The GUI was built (against Qt 5.9, with the `stepType` property stripped) but not run.
- The paper's quantitative results (conversion times vs. manual modelling, user study) were not reproduced. This replication checks the produced geometry and that the model works in Gazebo. Per-image conversion times were 1 to 4 s, including Blender.
- Gazebo shows harmless warnings in the container: ignition fuel config copy error, no render engine (headless), ALSA. `generated_world.world` uses absolute `file://` mesh paths, so worlds are only valid inside the container unless the output folder is mounted at the same path.
- The DAE checker applies a 5 % tolerance. Expected max gray comes from ImageMagick on the preprocessed image (resize >670 px, optional negate).
