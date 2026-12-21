"""Model C post-process: put every joint at its anatomical spot on the mannequin and weight all meshes from ONE
position-based field, so skin and clothing at the same place always move together. Geometry is never changed.
usage: python3 reweight.py in.glb out.glb"""
import json, struct, sys
import numpy as np

src, dst = sys.argv[1], sys.argv[2]
d = open(src, 'rb').read()
jl, = struct.unpack('<I', d[12:16]); G = json.loads(d[20:20 + jl]); bs = 20 + jl
bl, = struct.unpack('<I', d[bs:bs + 4]); BIN = bytearray(d[bs + 8:bs + 8 + bl])
CT = {5126: '<f4', 5123: '<u2', 5125: '<u4', 5121: 'u1'}; NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}


def view(i):
    a = G['accessors'][i]; bv = G['bufferViews'][a['bufferView']]
    n = NC[a['type']]; o = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    assert bv.get('byteStride', 0) in (0, n * np.dtype(CT[a['componentType']]).itemsize)
    return np.frombuffer(BIN, CT[a['componentType']], a['count'] * n, o).reshape(a['count'], n)


nodes = G['nodes']
parent = {c: i for i, n in enumerate(nodes) for c in n.get('children', [])}


def local(n):
    if 'matrix' in n:
        return np.array(n['matrix'], float).reshape(4, 4).T
    x, y, z, w = n.get('rotation', [0, 0, 0, 1])
    R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    M = np.eye(4); M[:3, :3] = R * np.array(n.get('scale', [1, 1, 1])); M[:3, 3] = n.get('translation', [0, 0, 0])
    return M


def world(i):
    return (world(parent[i]) @ local(nodes[i])) if i in parent else local(nodes[i])


joints = G['skins'][0]['joints']
name = [nodes[i]['name'].replace('mixamorig', '').lstrip(':') for i in joints]
J = {n: k for k, n in enumerate(name)}
W = [world(i) for i in joints]
ibm_acc = G['skins'][0]['inverseBindMatrices']
IBM = view(ibm_acc).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
pos = {n: W[k][:3, 3].copy() for n, k in J.items()}

# ---- anatomical joint positions (units = cm on the 192-tall mannequin), measured from the mannequin's cross-sections
XC = 3.8
NEW = {
    'Hips': (XC, 104, 0.5), 'Spine': (XC, 114, 0.3), 'Spine1': (XC, 127, -1.0), 'Spine2': (XC, 141, -2.0),
    'Neck': (4.6, 162, -5.5), 'Head': (4.8, 173.5, -3.5),
    'LeftArm': (22.0, 152.7, -4.0), 'LeftForeArm': (42.6, 128.4, -1.4), 'LeftHand': (57.6, 110.2, 6.3),
    'RightArm': (-14.8, 153.2, -3.6), 'RightForeArm': (-36.6, 128.2, -1.5), 'RightHand': (-52.0, 109.4, 7.2),
    'LeftUpLeg': (12.8, 99, 0.3), 'RightUpLeg': (-5.2, 99, 0.3),
}
# knee and ankle: centre of the mannequin's own leg cross-section at that height
meshes = {n['name']: G['meshes'][n['mesh']]['primitives'][0]['attributes'] for n in nodes if 'mesh' in n}
legP = np.vstack([view(meshes[m]['POSITION']) for m in ('m_legs', 'm_upper')])
for side, sel in (('Left', legP[:, 0] > XC), ('Right', legP[:, 0] < XC)):
    for bone, y in (('Leg', 54.0), ('Foot', 12.5)):
        s = legP[sel & (np.abs(legP[:, 1] - y) < 2.5)]
        c = (s.max(0) + s.min(0)) / 2
        NEW[side + bone] = (c[0], y, c[2])

# move the joints; every other joint keeps its offset from its moved parent (fingers, toes, clavicles)
newpos = {}
for k, n in enumerate(name):  # parents precede children in Mixamo order
    i = joints[k]; p = parent.get(i)
    if n in NEW:
        newpos[n] = np.array(NEW[n], float)
    elif p in joints and name[joints.index(p)] in newpos and not n.endswith('Shoulder'):
        pn = name[joints.index(p)]
        newpos[n] = pos[n] + (newpos[pn] - pos[pn])
    else:
        newpos[n] = pos[n].copy()
newW = []
for k, n in enumerate(name):
    M = W[k].copy(); M[:3, 3] = newpos[n]; newW.append(M)
for k, i in enumerate(joints):
    p = parent.get(i)
    PW = newW[joints.index(p)] if p in joints else (world(p) if p is not None else np.eye(4))
    L = np.linalg.inv(PW) @ newW[k]
    if 'matrix' in nodes[i]:  # the exporter writes whole matrices: keep the rotation and scale, move only the joint
        nodes[i]['matrix'] = [float(v) for v in L.T.reshape(16)]
    else:
        nodes[i]['translation'] = [float(v) for v in L[:3, 3]]
IBMv = view(ibm_acc)
for k in range(len(joints)):
    IBMv[k] = (np.linalg.inv(newW[k]) @ W[k] @ IBM[k]).T.reshape(16)

P_ = newpos


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def unit(v):
    return v / np.linalg.norm(v)


def seg_dist(P, a, b):
    ab = b - a; t = np.clip((P - a) @ ab / (ab @ ab), 0, 1)
    return np.linalg.norm(P - a - t[:, None] * ab, axis=1)


def joint_blend(P, jp, a, b, r):
    """0 on the parent side of joint jp, 1 on the child side; the plane bisects the two bones."""
    n = unit(unit(jp - a) + unit(b - jp))
    return sm(-r, r, (P - jp) @ n)


def arm_chain(P, side, out, factor):
    sh, el, wr = P_[side + 'Arm'], P_[side + 'ForeArm'], P_[side + 'Hand']
    tip = wr + unit(wr - el) * 18
    e = joint_blend(P, el, sh, wr, 5.0)
    w = joint_blend(P, wr, el, tip, 2.8)
    # the elbow plane only counts near/after the elbow; the wrist plane only past mid-forearm
    e = np.where((P - sh) @ unit(el - sh) < np.linalg.norm(el - sh) * .5, 0, e)
    w = np.where((P - el) @ unit(wr - el) < np.linalg.norm(wr - el) * .5, 0, w)
    out[:, J[side + 'Arm']] += factor * (1 - e)
    out[:, J[side + 'ForeArm']] += factor * e * (1 - w)
    out[:, J[side + 'Hand']] += factor * e * w


def trunk(P, out, factor):
    y = P[:, 1]; dx = P[:, 0] - XC
    a = sm(108, 118, y); b = sm(120, 132, y); c = sm(134, 148, y)
    out[:, J['Hips']] += factor * (1 - a)
    out[:, J['Spine']] += factor * a * (1 - b)
    out[:, J['Spine1']] += factor * a * b * (1 - c)
    top = factor * a * b * c
    # neck column, then clavicles toward the sides
    rn = np.hypot(P[:, 0] - P_['Neck'][0], P[:, 2] - P_['Neck'][2])
    nk = sm(157, 166, y) * (1 - sm(8.5, 12.5, rn))
    hd = sm(166, 174, y + .35 * (P[:, 2] + 5)) * (1 - sm(11, 16, rn) * (1 - sm(170, 176, y)))
    nk = nk * (1 - hd)
    out[:, J['Head']] += top * hd
    out[:, J['Neck']] += top * nk
    rest = top * (1 - hd - nk)
    s = sm(6, 17, np.abs(dx)) * sm(142, 154, y)
    out[:, J['LeftShoulder']] += rest * s * (dx > 0) * .75
    out[:, J['RightShoulder']] += rest * s * (dx <= 0) * .75
    out[:, J['Spine2']] += rest * (1 - .75 * s)


def leg_chain(P, side, out, factor):
    h, k, f = P_[side + 'UpLeg'], P_[side + 'Leg'], P_[side + 'Foot']
    y = P[:, 1]
    knee = 1 - sm(k[1] - 6.5, k[1] + 6.5, y)
    ank = 1 - sm(f[1] - 3.5, f[1] + 4.0, y)
    out[:, J[side + 'UpLeg']] += factor * (1 - knee)
    out[:, J[side + 'Leg']] += factor * knee * (1 - ank)
    toe = sm(P_[side + 'ToeBase'][2] - 3.5, P_[side + 'ToeBase'][2] + 2.0, P[:, 2]) * (y < 9)
    out[:, J[side + 'Foot']] += factor * knee * ank * (1 - toe)
    out[:, J[side + 'ToeBase']] += factor * knee * ank * toe


def field(P, kind):
    """kind: arm (mannequin arms/hands), jersey, lower (pants, legs, socks, shoes), head"""
    out = np.zeros((len(P), len(name)))
    if kind == 'lower':
        y = P[:, 1]
        leg = 1 - sm(89, 107, y)
        sl = sm(XC - 3, XC + 3, P[:, 0])
        leg_chain(P, 'Left', out, leg * sl)
        leg_chain(P, 'Right', out, leg * (1 - sl))
        trunk(P, out, 1 - leg)
        return out
    if kind == 'head':
        trunk(P, out, np.ones(len(P)))
        return out
    total = np.zeros(len(P))
    for side, sg in (('Left', 1), ('Right', -1)):
        sh, el, wr = P_[side + 'Arm'], P_[side + 'ForeArm'], P_[side + 'Hand']
        u = unit(el - sh)
        t = (P - sh) @ u
        on = (sg * (P[:, 0] - XC) > 0).astype(float)
        a = sm(-4.0, 11.0, t) * on
        if kind == 'jersey':
            rho = np.minimum(seg_dist(P, sh, el), seg_dist(P, el, wr))
            a = a * (1 - sm(9.0, 13.5, rho))
        arm_chain(P, side, out, a)
        total += a
    rest = 1 - np.clip(total, 0, 1)
    low = rest * (1 - sm(89, 107, P[:, 1]))  # a long jersey hem follows the thighs exactly like the pants under it
    sl = sm(XC - 3, XC + 3, P[:, 0])
    leg_chain(P, 'Left', out, low * sl)
    leg_chain(P, 'Right', out, low * (1 - sl))
    trunk(P, out, rest - low)
    return out


mesh_of = {n['name']: n['mesh'] for n in nodes if 'mesh' in n}
DENSE = {}


def smooth(P, idx, F, iters):
    _, w = np.unique(np.round(P * 20).astype(np.int64), axis=0, return_inverse=True)
    w = w.ravel(); n = w.max() + 1
    T = w[idx.astype(np.int64)].reshape(-1, 3)
    E = np.unique(np.vstack([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]], T[:, [1, 0]], T[:, [2, 1]], T[:, [0, 2]]]), axis=0)
    V = np.zeros((n, F.shape[1])); V[w] = F
    deg = np.bincount(E[:, 0], minlength=n).astype(float)
    for _ in range(iters):
        acc = np.zeros_like(V); np.add.at(acc, E[:, 0], V[E[:, 1]])
        V = np.where(deg[:, None] > 0, .5 * V + .5 * acc / np.maximum(deg, 1)[:, None], V)
    return V[w]


def nearest(P, Q, k):
    d = np.empty((len(P), k)); ix = np.empty((len(P), k), int)
    for s0 in range(0, len(P), 1500):
        D = np.linalg.norm(P[s0:s0 + 1500, None] - Q[None], axis=2)
        i = np.argpartition(D, k, axis=1)[:, :k]
        ix[s0:s0 + 1500] = i; d[s0:s0 + 1500] = np.take_along_axis(D, i, 1)
    return d, ix


def under_cloth(P, F):
    Q = view(meshes['jersey_default']['POSITION']).astype(float)
    d, ix = nearest(P, Q, 4)
    wt = 1 / (d + .3); wt /= wt.sum(1, keepdims=True)
    C = (DENSE['jersey_default'][ix] * wt[:, :, None]).sum(1)
    cover = 1 - sm(2.5, 6.0, d.min(1))
    return F * (1 - cover[:, None]) + C * cover[:, None], cover


for mname, at in sorted(meshes.items(), key=lambda kv: (kv[0] != 'jersey_default', kv[0])):
    P = view(at['POSITION']).astype(float)
    if mname == 'm_body':
        kind = 'arm'
    elif mname.startswith(('jersey', 'shirt')):
        kind = 'jersey'
    elif mname == 'm_head':
        kind = 'head'
    else:
        kind = 'lower'
    F = field(P, kind)
    if kind == 'jersey':
        F = smooth(P, view(G['meshes'][mesh_of[mname]]['primitives'][0]['indices']).ravel(), F, 4)
    if mname == 'm_body':
        kind = 'arm'
    elif mname.startswith(('jersey', 'shirt')):
        kind = 'jersey'
    elif mname == 'm_head':
        kind = 'head'
    else:
        kind = 'lower'
    F = field(P, kind)
    if kind == 'jersey':
        F = smooth(P, view(G['meshes'][mesh_of[mname]]['primitives'][0]['indices']).ravel(), F, 4)
        raw = field(P, kind)
        sleeve = np.zeros(len(P))
        for side, sg in (('Left', 1), ('Right', -1)):
            sh, el = P_[side + 'Arm'], P_[side + 'ForeArm']
            sleeve = np.maximum(sleeve, sm(4.0, 9.0, (P - sh) @ unit(el - sh)) * (sg * (P[:, 0] - XC) > 0) * (1 - sm(11, 14, seg_dist(P, sh, el))))
        F = F * (1 - sleeve[:, None]) + raw * sleeve[:, None]
    if mname == 'm_body':
        F, cover = under_cloth(P, F)
    DENSE[mname] = F
    top = np.argsort(-F, axis=1)[:, :4]
    w = np.take_along_axis(F, top, 1)
    w /= w.sum(1, keepdims=True)
    top[w <= 1e-5] = 0
    view(at['JOINTS_0'])[:] = top
    view(at['WEIGHTS_0'])[:] = w

# skin that is always under the pants sits a few mm inside them, so it cannot flicker through (hidden skin only)
for mname, depth in (('m_legs', .7), ('m_upper', .7), ('undersocks_default', .4), ('undersocks_above_knee', .4), ('socks_high', .3)):
    at = meshes[mname]
    V, N = view(at['POSITION']), view(at['NORMAL'])
    under = sm(48.0, 50.0, V[:, 1].astype(float))
    V[:] = V - N * (depth * under)[:, None]
# skin that every jersey cut fully hides is not drawn at all, so it can never poke through (sleeve openings keep a margin)
def covered(P, N, mesh, far=9.0):
    V = view(meshes[mesh]['POSITION']).astype(float)
    T = view(G['meshes'][mesh_of[mesh]]['primitives'][0]['indices']).ravel().astype(np.int64).reshape(-1, 3)
    A, E1, E2 = V[T[:, 0]], V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]
    O = P - N * 1.0
    hit = np.zeros(len(P), bool)
    for s0 in range(0, len(P), 400):
        o, n = O[s0:s0 + 400], N[s0:s0 + 400]
        pv = np.cross(n[:, None], E2[None]); det = (pv * E1[None]).sum(2)
        inv = 1 / np.where(np.abs(det) < 1e-9, 1e9, det)
        tv = o[:, None] - A[None]; u = (tv * pv).sum(2) * inv
        qv = np.cross(tv, E1[None]); v = (n[:, None] * qv).sum(2) * inv
        t = (E2[None] * qv).sum(2) * inv
        hit[s0:s0 + 400] = ((np.abs(det) > 1e-9) & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0) & (t < far + 1)).any(1)
    return hit


P = view(meshes['m_body']['POSITION']).astype(float)
N = view(meshes['m_body']['NORMAL']).astype(float)
hid = np.ones(len(P), bool)
for cut in ('jersey_default', 'jersey_long', 'jersey_tight', 'jersey_fan'):
    hid &= covered(P, N, cut)
I = view(G['meshes'][mesh_of['m_body']]['primitives'][0]['indices'])
T = I.ravel().astype(np.int64).reshape(-1, 3)
_, w = np.unique(np.round(P * 20).astype(np.int64), axis=0, return_inverse=True); w = w.ravel()
h = np.ones(w.max() + 1, bool); np.logical_and.at(h, w, hid)
# skin under the cloth that stays drawn sits deeper the further it is from an opening
depth = np.zeros(len(h)); ring = h.copy()
for k in range(4):
    depth[ring] += .45
    ot = ~ring[w[T]].all(1); ring = ring.copy(); ring[w[T[ot]].ravel()] = False
Vw = view(meshes['m_body']['POSITION'])
Vw[:] = P - N * depth[w][:, None]
for _ in range(2):  # keep two rings of skin inside every opening
    open_tri = ~h[w[T]].all(1)
    h[w[T[open_tri]].ravel()] = False
drop = h[w[T]].all(1)
# the upper arm and shoulder up inside the sleeve: everything short of the shortest sleeve opening
for side, sg in (('Left', 1), ('Right', -1)):
    sh, el = P_[side + 'Arm'], P_[side + 'ForeArm']
    u = unit(el - sh)
    ends = []
    for cut in ('jersey_default', 'jersey_long', 'jersey_tight', 'jersey_fan'):
        V = view(meshes[cut]['POSITION']).astype(float)
        near = (sg * (V[:, 0] - XC) > 0) & (seg_dist(V, sh + u * 6, el + u * 8) < 9)
        ends.append(np.percentile((V[near] - sh) @ u, 98))
    end = min(ends)
    t = (P - sh) @ u
    inside = (sg * (P[:, 0] - XC) > 0) & (t < end - 1.5) & ((P[:, 1] < 150) | (np.abs(P[:, 0] - XC) > 11))
    drop |= inside[T].all(1)
    print(side, 'sleeve ends', np.round(ends, 1), 'cm down the upper arm')
T2 = T.copy(); T2[drop] = T2[drop][:, [0, 0, 0]]
I[:] = T2.reshape(I.shape)
print('hidden skin triangles removed:', int(drop.sum()), 'of', len(T))

js = json.dumps(G, separators=(',', ':')).encode(); js += b' ' * (-len(js) % 4)
out = b'glTF' + struct.pack('<II', 2, 12 + 8 + len(js) + 8 + len(BIN)) + struct.pack('<I', len(js)) + b'JSON' + js + \
      struct.pack('<I', len(BIN)) + b'BIN\x00' + bytes(BIN)
open(dst, 'wb').write(out)
for n in ('Hips', 'Head', 'LeftArm', 'LeftForeArm', 'LeftHand', 'LeftUpLeg', 'LeftLeg', 'LeftFoot', 'RightLeg', 'RightFoot'):
    print(n, np.round(pos[n], 1), '->', np.round(P_[n], 1))
