# LIRS-WCT (ICRA 2020) — grayscale image -> textured DAE mesh + Gazebo world.
# Console tool + Qt GUI built on Ubuntu 18.04 (the era targeted by dependencies.sh),
# Blender 2.79b (used by the tool to re-import/re-export the DAE) and Gazebo 9 for a
# headless spawn test.
#
# Build:   docker build --progress=plain -t osrr/forrest-z__lirs-wct:demo .
#
# Demo (headless, self-terminating; prints "[demo] RESULT: PASS|FAIL"):
#          docker run --rm --name osrr_lirswct osrr/forrest-z__lirs-wct:demo
#   1. lirs_wct_console on example/map4.png (README command: -k -z 0.15 -l 0.05, texture3.jpg)
#      and example/labyrinth1.jpg (-c -z 0.05 -l 0.05, texture8.jpg), plus PNG->STL->DAE on map1.png
#   2. docker/check_dae.py: vertices/faces, bounding box vs. image size x scale and wall height
#   3. gzserver loads generated_world.world, checks that model "my_mesh" exists and that a
#      sphere dropped above the mesh comes to rest on it (mesh collision works)
#
# Convert your own image (outputs land in the mounted folder):
#          docker run --rm -v $PWD/out:/out osrr/forrest-z__lirs-wct:demo \
#              lirs_wct_console -i /opt/lirs-wct/example/map2.png -o map2 -f /out \
#              -t /opt/lirs-wct/example/texture3.jpg -k -z 0.15 -l 0.05
#
# GUI (built, optional; needs X11):
#          xhost +local:docker
#          docker run --rm -it -e DISPLAY=$DISPLAY -v /tmp/.X11-unix:/tmp/.X11-unix \
#              osrr/forrest-z__lirs-wct:demo lirs_wct_gui

FROM ubuntu:18.04

ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 LC_ALL=C.UTF-8

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential cmake wget ca-certificates bzip2 \
        libeigen3-dev libassimp-dev libmagick++-dev libboost-all-dev \
        qtbase5-dev libgl-dev imagemagick \
        libglu1-mesa libxi6 libxxf86vm1 libxfixes3 libxrender1 libgl1-mesa-glx \
        gazebo9 python3 python3-numpy \
    && rm -rf /var/lib/apt/lists/*

# Blender 2.79b at <root>/ThirdParty/blender/blender: the console tool looks for it
# relative to its own executable (<root>/release/lirs_wct_console).
RUN mkdir -p /opt/lirs-wct/ThirdParty && cd /opt/lirs-wct/ThirdParty \
    && wget -q -O blender.tar.bz2 https://download.blender.org/release/Blender2.79/blender-2.79b-linux-glibc219-x86_64.tar.bz2 \
    && tar -xjf blender.tar.bz2 && mv blender-2.79b-linux-glibc219-x86_64 blender && rm blender.tar.bz2

COPY . /opt/lirs-wct/src
# The .ui uses QAbstractSpinBox::stepType (Qt >= 5.12); bionic ships Qt 5.9 and the
# beineri Qt 5.12 PPA is not needed for that alone: drop the (default-valued) property
# in the in-image copy only.
RUN cd /opt/lirs-wct/src \
    && sed -i '/<property name="stepType">/,/<\/property>/d' lirs_wct_gui/ui/mainwindow.ui \
    && cmake -Hlirs_wct_console -B/tmp/b_console && cmake --build /tmp/b_console -- -j"$(nproc)" \
    && cmake -Hlirs_wct_gui -B/tmp/b_gui && cmake --build /tmp/b_gui -- -j"$(nproc)" \
    && mkdir -p /opt/lirs-wct/release \
    && cp /tmp/b_console/lirs_wct_console /tmp/b_gui/lirs_wct_gui /opt/lirs-wct/release/ \
    && ln -s /opt/lirs-wct/src/example /opt/lirs-wct/example \
    && rm -rf /tmp/b_console /tmp/b_gui

ENV PATH=/opt/lirs-wct/release:$PATH \
    GAZEBO_MASTER_URI=http://localhost:11402

WORKDIR /opt/lirs-wct
CMD ["bash", "/opt/lirs-wct/src/docker/run_demo.sh"]
