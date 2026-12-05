#!/usr/bin/env python3
"""Inspect a COLLADA (.dae) file produced by lirs_wct_console.

Counts vertices/triangles, applies the visual-scene node transforms, converts the
bounding box to Z-up (Gazebo) and compares it against the expected size:
  footprint = image_width * scale  x  image_height * scale
  height    = scale * (1 + zscale * max_gray)      (heightmap.cpp: z = 1 + zscale*pixel)
Usage: check_dae.py model.dae W H scale zscale max_gray
Prints a summary line and exits 0 if all checks pass (5 % tolerance).
"""
import sys
import xml.etree.ElementTree as ET
import numpy as np


def strip(tag):
    return tag.split('}', 1)[-1]


def node_matrix(node):
    m = np.eye(4)
    for ch in node:
        t = strip(ch.tag)
        vals = [float(v) for v in (ch.text or '').split()]
        if t == 'matrix':
            m = m @ np.array(vals).reshape(4, 4)
        elif t == 'translate':
            tm = np.eye(4); tm[:3, 3] = vals; m = m @ tm
        elif t == 'scale':
            m = m @ np.diag(vals + [1.0])
        elif t == 'rotate':
            ax = np.array(vals[:3]); a = np.radians(vals[3])
            ax = ax / (np.linalg.norm(ax) or 1)
            x, y, z = ax; c, s = np.cos(a), np.sin(a); C = 1 - c
            r = np.eye(4)
            r[:3, :3] = [[c + x*x*C, x*y*C - z*s, x*z*C + y*s],
                         [y*x*C + z*s, c + y*y*C, y*z*C - x*s],
                         [z*x*C - y*s, z*y*C + x*s, c + z*z*C]]
            m = m @ r
    return m


def main():
    path = sys.argv[1]
    W, H, scale, zscale, gmax = (float(a) for a in sys.argv[2:7])
    root = ET.parse(path).getroot()
    up = 'Y_UP'
    for e in root.iter():
        if strip(e.tag) == 'up_axis':
            up = e.text.strip()

    # geometry id -> (positions Nx3, n_triangles)
    geoms = {}
    for g in root.iter():
        if strip(g.tag) != 'geometry':
            continue
        sources = {}
        for s in g.iter():
            if strip(s.tag) == 'source':
                for fa in s:
                    if strip(fa.tag) == 'float_array':
                        sources[s.get('id')] = np.array(fa.text.split(), float)
        verts_src = {}
        for v in g.iter():
            if strip(v.tag) == 'vertices':
                for inp in v:
                    if inp.get('semantic') == 'POSITION':
                        verts_src[v.get('id')] = inp.get('source').lstrip('#')
        pos = None
        for vid, sid in verts_src.items():
            pos = sources[sid].reshape(-1, 3)
        ntri = 0
        for p in g.iter():
            t = strip(p.tag)
            if t == 'triangles':
                ntri += int(p.get('count'))
            elif t == 'polylist':
                vc = [int(x) for x in next(c for c in p if strip(c.tag) == 'vcount').text.split()]
                ntri += sum(max(0, k - 2) for k in vc)
            elif t == 'polygons':
                ntri += int(p.get('count'))
        if pos is not None:
            geoms[g.get('id')] = (pos, ntri)

    # walk visual scene, apply transforms
    allpts, nverts, ntris = [], 0, 0

    def walk(node, parent):
        nonlocal nverts, ntris
        m = parent @ node_matrix(node)
        for ch in node:
            t = strip(ch.tag)
            if t == 'instance_geometry':
                pos, nt = geoms[ch.get('url').lstrip('#')]
                hp = np.c_[pos, np.ones(len(pos))] @ m.T
                allpts.append(hp[:, :3]); nverts += len(pos); ntris += nt
            elif t == 'node':
                walk(ch, m)

    for vs in root.iter():
        if strip(vs.tag) == 'visual_scene':
            for n in vs:
                if strip(n.tag) == 'node':
                    walk(n, np.eye(4))
    if not allpts:
        print('[check] no geometry instanced in visual scene'); return 1
    pts = np.vstack(allpts)
    if up == 'Y_UP':      # COLLADA Y-up -> Gazebo Z-up: (x, y, z) -> (x, -z, y)
        pts = np.c_[pts[:, 0], -pts[:, 2], pts[:, 1]]
    elif up == 'X_UP':
        pts = np.c_[-pts[:, 1], pts[:, 2], pts[:, 0]]
    lo, hi = pts.min(0), pts.max(0)
    ext = hi - lo
    exp = np.array([W * scale, H * scale, scale * (1 + zscale * gmax)])
    rel = np.abs(ext - exp) / exp
    ok = bool(np.all(rel < 0.05)) and ntris > 0
    print(f'[check] {path}: up_axis={up} geometries={len(geoms)} vertices={nverts} triangles={ntris}')
    print(f'[check]   bbox min={np.round(lo, 3).tolist()} max={np.round(hi, 3).tolist()}')
    print(f'[check]   extent={np.round(ext, 3).tolist()} expected={np.round(exp, 3).tolist()} '
          f'rel_err={np.round(rel, 4).tolist()} -> {"OK" if ok else "MISMATCH"}')
    c = (lo + hi) / 2
    print(f'[check]   center_xy {c[0]:.3f} {c[1]:.3f}')
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
