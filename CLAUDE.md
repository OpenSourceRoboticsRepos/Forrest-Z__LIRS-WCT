# CLAUDE.md

## What this is

LIRS-WCT (LIRS World Construction Tool), code for "Automatic tool for Gazebo world construction: from a grayscale image to a 3D solid model" (Abbyasov et al., ICRA 2020). It turns a grayscale PNG/JPG (a heightmap or a black/white maze/map) into a solid, optionally textured 3D mesh (STL or COLLADA DAE) and writes a Gazebo world file (`generated_world.world`) that includes the mesh as a static model with visual and collision geometry. It ships a console tool and a Qt GUI that wraps the console tool. This repo is a GitHub fork of the GitLab original (gitlab.com/LIRS_Projects/LIRS-WCT).

## Build (native)

`deploy.sh` runs `dependencies.sh` (apt packages + Blender 2.79b into `ThirdParty/blender` + Qt 5.12 from the beineri PPA on 16.04/18.04) and then `build.sh` (CMake builds of both tools, binaries copied to `release/`).

- Console: CMake, C++11, Eigen3, Assimp, Boost (system, filesystem, program_options), ImageMagick Magick++.
- GUI: Qt5 Widgets (CMake prefix `/opt/qt512`, but the system Qt5 works too).
- Runtime: the console tool calls `<root>/ThirdParty/blender/blender --background --python script.py` (root = parent of the executable's folder) to re-import/re-export the DAE through Blender. If Blender is missing it only prints "Blender doesn't exist!" and keeps the Assimp-written DAE.

## Run

```
cd release
./lirs_wct_console -i ../example/map4.png -o map4 -f ../test4 -t ../example/texture3.jpg -k -z 0.15 -l 0.05
./lirs_wct_console -i ../example/map1.png -o map1 -f ../test2 -p -z 0.15                 # PNG -> STL
./lirs_wct_console -i ../test2/map1.stl -o map3 -f ../test3 -t ../example/texture8.jpg -s -z 0.15 -l 0.05   # STL -> DAE
gazebo ../test4/generated_world.world
```
Flags: `-k` image->DAE (default), `-p` image->STL, `-s` STL->DAE, `-c` negate, `-g` grayscale, `-z` height scale per gray level, `-l` overall scale, `-x` X rotation (default -90 deg, i.e. Y-up for COLLADA). Images larger than 670x670 are resized to fit 650x650.

## Architecture (lirs_wct_console)

- `main.cpp`: option parsing (Boost.PO), image preprocessing with Magick++ (resize, negate, grayscale, re-save as PNG), mode dispatch, Blender call.
- `heightmap.cpp` + `libtrix.cpp`: heightmap -> closed triangle mesh (two triangles per pixel, corner z = 1 + zscale * gray averaged over neighbours, walls and bottom), written as binary STL (`png2stl.cpp`).
- `png2dae.cpp`, `ModelLoader.cpp`, `Mesh.cpp`: read the STL with Assimp, compute UVs, attach the texture as a material, put scale/rotation into the root node matrix, export COLLADA with Assimp.
- Note: the Assimp DAE is Y-up (root-node matrix holds scale and the -90 deg X rotation); after the Blender round-trip the exported DAE is Z_UP with the transform baked in, footprint x in [0, W*l], y in [0, H*l], z in [0, l*(1+z*max_gray)].
- `world_creator.cpp`: writes `generated_world.world` (SDF 1.4, sun + static model with mesh visual/collision via `file://` absolute path).
- `script_generator.cpp`: Blender Python script (import + export collada).
- `lirs_wct_gui/`: Qt front end that builds the console command line.

## Docker (replication)

- `Dockerfile` (Ubuntu 18.04, system Qt 5.9 (the GUI `.ui` `stepType` property, Qt >= 5.12, is stripped in the in-image copy), Blender 2.79b in `/opt/lirs-wct/ThirdParty/blender`, Gazebo 9 from Ubuntu universe). Binaries in `/opt/lirs-wct/release` (on PATH), examples in `/opt/lirs-wct/example`.
- `docker/run_demo.sh` (default CMD): converts map4.png (README command), labyrinth2.png (with `-c`), map6.jpg, and map1.png PNG->STL->DAE; `docker/check_dae.py` checks vertex/triangle counts and bounding box against image size x scale and wall height; then gzserver loads the generated world, checks `my_mesh` exists and drops a sphere on it to confirm the collision mesh works. Ends with `[demo] RESULT: PASS|FAIL`.

```
docker build --progress=plain -t osrr/forrest-z__lirs-wct:demo .
docker run --rm --name osrr_lirswct osrr/forrest-z__lirs-wct:demo
```

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/forrest-z__lirs-wct:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/forrest-z__lirs-wct:demo osrr/forrest-z__lirs-wct:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).
