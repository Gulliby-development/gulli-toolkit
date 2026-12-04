import sys, json, numpy as np
from PIL import Image
from scipy import ndimage as nd
MEDIA = sys.argv[1]; OURS = sys.argv[2]; OUT = sys.argv[3]
floors = [('RFC',[213]),('WC',[279]),('DM',[291,292]),('SFK',[310,311,316,312,313,314,315]),
 ('BFD',[221,222,223]),('STOCKS',[225]),('GNOMER',[226,227,228,229]),('RFK',[301]),('SM',[302,303,304,305]),
 ('RFD',[300]),('ULDA',[230,231]),('ZF',[219]),('MARA',[280,281]),('BRD',[242,243]),('DME',[239,240]),
 ('DMN',[235]),('DMW',[236,237,238]),('STRATL',[317]),('STRATU',[318])]
W,H = 1503,1002; B = 60; R = 40
only = sys.argv[4:] 
def edges(lum, s1=1.5, s2=2.5):
    g = nd.gaussian_filter(lum, s1)
    m = np.hypot(nd.sobel(g,0), nd.sobel(g,1))
    m = np.minimum(m, np.percentile(m, 99))
    return nd.gaussian_filter(m, s2)
def lum(img): return np.asarray(img.convert('L'), dtype=np.float64)
def warp(e, sx, sy):
    # output(p) = e((p-c)/s + c)  -> AC content scaled by s about center
    cy, cx = (H-1)/2, (W-1)/2
    return nd.affine_transform(e, [1/sy, 1/sx], offset=[cy-cy/sy, cx-cx/sx], order=1, mode='constant')
def ncc_shifts(A, Bw):
    # A: ours edges, Bw: warped AC edges, full size. Correlate interior of A against Bw shifted by (dy,dx):
    # score(dy,dx) = corr(A[i], Bw[i - d])  i.e. AC content moved by +d
    a = A[B:H-B, B:W-B]; a = (a - a.mean()) / a.std()
    h, w = a.shape
    # region of Bw covering all shifts
    Bp = Bw[B-R:H-B+R, B-R:W-B+R]
    import scipy.fft as sf
    F = lambda x, sh: sf.rfft2(x, sh, workers=-1)
    sh = (sf.next_fast_len(Bp.shape[0]+h, True), sf.next_fast_len(Bp.shape[1]+w, True))
    # cross-correlation: c[k] = sum_i a[i] * Bp[i + k], k in 0..2R
    c = sf.irfft2(F(Bp, sh) * np.conj(F(a, sh)), sh)[:2*R+1, :2*R+1]
    ones = np.ones_like(a)
    s1 = sf.irfft2(F(Bp, sh) * np.conj(F(ones, sh)), sh)[:2*R+1, :2*R+1]
    s2 = sf.irfft2(F(Bp**2, sh) * np.conj(F(ones, sh)), sh)[:2*R+1, :2*R+1]
    n = a.size
    var = np.maximum(s2/n - (s1/n)**2, 1e-12)
    ncc = c / n / np.sqrt(var)
    # index k corresponds to Bp offset k: a[i] vs Bw[i + B + k - R]  -> AC moved by d = R - k
    return ncc[::-1, ::-1]  # now index [R+dy, R+dx] = AC moved by (dy,dx)
results = []
for key, ids in floors:
    for fl, mid in enumerate(ids, 1):
        name = f'{key}{fl}'
        if only and name not in only: continue
        ac = Image.open(f'{MEDIA}/{mid}.blp').convert('RGB')
        ah = 670 if mid == 225 else 683
        acs = ac.crop((0,0,1024,ah)).resize((W,H), Image.BICUBIC)
        ours = Image.open(f'{OURS}/{name}.jpg').convert('RGB')
        assert ours.size == (W,H), ours.size
        A = edges(lum(ours)); E = edges(lum(acs))
        best = None; table = {}
        def ev(sx, sy):
            k = (round(sx,4), round(sy,4))
            if k not in table:
                m = ncc_shifts(A, warp(E, sx, sy))
                j = np.unravel_index(np.argmax(m), m.shape)
                table[k] = (m.max(), j[1]-R, j[0]-R, m[R,R] if k==(1.0,1.0) else None)
            return table[k]
        grid = np.arange(0.94, 1.0601, 0.02)
        for sx in grid:
            for sy in grid: ev(sx, sy)
        k0 = max(table, key=lambda k: table[k][0])
        for step in (0.01, 0.005, 0.0025):
            for sx in (k0[0]-step, k0[0], k0[0]+step):
                for sy in (k0[1]-step, k0[1], k0[1]+step): ev(sx, sy)
            k0 = max(table, key=lambda k: table[k][0])
        id0 = ev(1.0, 1.0)
        # identity score at zero shift
        m1 = ncc_shifts(A, E); zero = m1[R,R]
        # also best pure shift at scale 1
        j = np.unravel_index(np.argmax(m1), m1.shape)
        sc, dx, dy, _ = table[k0]
        sx, sy = k0
        # max displacement over interior (arrow error) ours_pos - ac_pos = (s-1)*(p-c) + d
        hx, hy = (W-1)/2 - B, (H-1)/2 - B
        maxerr = max(abs((sx-1)*hx)+abs(dx), 0), max(abs((sy-1)*hy)+abs(dy), 0)
        r = dict(name=name, id=mid, dx=int(dx), dy=int(dy), sx=sx, sy=sy, ncc=float(sc), ncc0=float(zero),
                 s1dx=int(j[1]-R), s1dy=int(j[0]-R), s1ncc=float(m1.max()), maxerr_x=float(maxerr[0]), maxerr_y=float(maxerr[1]))
        results.append(r); print(json.dumps(r), flush=True)
        # overlay
        np.save(f'{OUT}/E_{name}.npy', E.astype(np.float32))
json.dump(results, open(f'{OUT}/results.json' if not only else f'{OUT}/results_part.json','w'), indent=1)
