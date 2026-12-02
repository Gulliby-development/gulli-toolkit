"""The game's own texture format for the release: BLP2 with DXT1 (BC1) blocks and a full mip chain.

A floor as a 24-bit TGA is 6 MB and hardly packs (the drawings fill the whole texture), so 73 of
them made a 350 MB release zip. The same floor as DXT1 is 1.4 MB with its mips and packs to about
1 MB, and the game picks Maps/<KEY><floor>.blp by the same path, since Map.lua names no extension.
maps.py --blp writes them (the Release workflow does, for DungeonPrep). NumPy and Pillow only."""
import struct
import numpy as np
from PIL import Image


def to565(c):
    c = np.clip(np.rint(c), 0, 255).astype(np.int32)
    return ((c[..., 0] >> 3) << 11) | ((c[..., 1] >> 2) << 5) | (c[..., 2] >> 3)


def from565(v):
    r = (v >> 11) & 31; g = (v >> 5) & 63; b = v & 31
    return np.stack([(r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2)], -1).astype(np.float32)


def bc1(img):
    """img: HxWx3 uint8, H and W multiples of 4. Returns the BC1 bytes."""
    h, w, _ = img.shape
    blocks = img.reshape(h // 4, 4, w // 4, 4, 3).transpose(0, 2, 1, 3, 4).reshape(-1, 16, 3).astype(np.float32)
    mean = blocks.mean(1, keepdims=True)
    d = blocks - mean
    cov = np.einsum("bpi,bpj->bij", d, d)
    axis = np.ones((len(blocks), 3), np.float32)
    for _ in range(8):  # power iteration for the main axis
        axis = np.einsum("bij,bj->bi", cov, axis)
        n = np.linalg.norm(axis, axis=1, keepdims=True)
        axis = np.where(n > 1e-6, axis / np.maximum(n, 1e-6), np.float32(0.57735))
    t = np.einsum("bpi,bi->bp", d, axis)
    lo, hi = t.min(1), t.max(1)
    inset = (hi - lo) / 16
    lo, hi = lo + inset, hi - inset
    e0 = mean[:, 0] + axis * hi[:, None]
    e1 = mean[:, 0] + axis * lo[:, None]
    c0, c1 = to565(e0), to565(e1)
    swap = c0 < c1
    c0, c1 = np.where(swap, c1, c0), np.where(swap, c0, c1)
    same = c0 == c1
    # 4-colour mode needs c0 > c1; a flat block uses index 0 everywhere
    p0, p1 = from565(c0), from565(c1)
    pal = np.stack([p0, p1, (2 * p0 + p1) / 3, (p0 + 2 * p1) / 3], 1)
    dist = ((blocks[:, :, None, :] - pal[:, None, :, :]) ** 2).sum(-1)
    idx = dist.argmin(2).astype(np.uint32)
    idx[same] = 0
    bits = (idx << (2 * np.arange(16, dtype=np.uint32))).sum(1).astype(np.uint32)
    out = np.zeros((len(blocks), 2), np.uint32)
    out[:, 0] = (c0.astype(np.uint32) & 0xFFFF) | (c1.astype(np.uint32) << 16)
    out[:, 1] = bits
    return out.astype("<u4").tobytes()


def pad4(a):
    h, w, _ = a.shape
    H, W = max(4, (h + 3) // 4 * 4), max(4, (w + 3) // 4 * 4)
    if (H, W) == (h, w):
        return a
    out = np.zeros((H, W, 3), np.uint8)
    out[:h, :w] = a
    out[h:, :w] = a[-1:, :]
    out[:, w:] = out[:, w - 1:w]
    return out


def save_blp(image, path):
    img = image.convert("RGB")
    w, h = img.size
    mips = []
    while True:
        mips.append(bc1(pad4(np.asarray(img))))
        if img.size == (1, 1) or len(mips) == 16:
            break
        img = img.resize((max(1, img.size[0] // 2), max(1, img.size[1] // 2)), Image.LANCZOS)
    offsets, sizes, pos = [], [], 1172
    for m in mips:
        offsets.append(pos); sizes.append(len(m)); pos += len(m)
    offsets += [0] * (16 - len(mips)); sizes += [0] * (16 - len(mips))
    head = b"BLP2" + struct.pack("<IBBBBII", 1, 2, 0, 0, 1, w, h)
    head += struct.pack("<16I", *offsets) + struct.pack("<16I", *sizes) + b"\0" * 1024
    with open(path, "wb") as f:
        f.write(head)
        for m in mips:
            f.write(m)


def load_blp_mip0(path):
    """Decodes mip 0 back (for checks)."""
    data = open(path, "rb").read()
    w, h = struct.unpack_from("<II", data, 12)
    off = struct.unpack_from("<16I", data, 20)[0]
    n = (w // 4) * (h // 4)
    words = np.frombuffer(data, "<u4", n * 2, off).reshape(n, 2)
    c0 = words[:, 0] & 0xFFFF; c1 = words[:, 0] >> 16
    p0, p1 = from565(c0.astype(np.int64)), from565(c1.astype(np.int64))
    four = (c0 > c1)[:, None]
    pal = np.stack([p0, p1, np.where(four, (2 * p0 + p1) / 3, (p0 + p1) / 2), np.where(four, (p0 + 2 * p1) / 3, 0)], 1)
    idx = (words[:, 1][:, None] >> (2 * np.arange(16, dtype=np.uint32))) & 3
    px = np.take_along_axis(pal, idx[:, :, None].astype(np.int64).repeat(3, 2), 1)
    img = px.reshape(h // 4, w // 4, 4, 4, 3).transpose(0, 2, 1, 3, 4).reshape(h, w, 3)
    return np.clip(np.rint(img), 0, 255).astype(np.uint8)
