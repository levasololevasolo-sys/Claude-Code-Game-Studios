"""Key out the flat background of a Midjourney render and cut its objects.

Midjourney renders the props of «Chur: Last Light of Nav» on a flat magenta
background (owner 2026-12-08: draw through Midjourney). The background is never
exactly #FF00FF: it drifts to pink or plum, so the key colour is read from the
image border (the median of the outer 4 px) and keyed by colour distance with a
soft edge; the key colour spilled on the rim is pulled out.

    key(im)            -> RGBA array with the background keyed out
    pieces(rgba, ...)  -> [RGBA crops], one per separate object, left to right
    trim(rgba)         -> RGBA crop to the alpha box

Used by the asset scripts next to this file (props.py, chests_mj.py,
dress_caves.py). Deterministic.
"""
import numpy as np
from PIL import Image
from scipy import ndimage


def border_colour(a):
    """Median RGB of the outer 4 px of an HxWx3 float array."""
    e = np.concatenate([a[:4].reshape(-1, 3), a[-4:].reshape(-1, 3),
                        a[:, :4].reshape(-1, 3), a[:, -4:].reshape(-1, 3)])
    return np.median(e, axis=0)


def row_colour(a):
    """Per-row key colour (H x 1 x 3): the median of each row's outer 6 px left
    and right, for a render whose background is a vertical gradient."""
    e = np.concatenate([a[:, :6], a[:, -6:]], axis=1)
    return np.median(e, axis=1)[:, None, :]


def above_ground(im, dark=60.0, share=0.6):
    """`im` cropped just above a drawn ground line: the first row in the lower
    half where most pixels are dark (Midjourney sometimes stands the props on a
    black line over a floor band). Unchanged when there is none."""
    a = np.asarray(im.convert('RGB')).astype(np.float32)
    h = a.shape[0]
    for y in range(h // 2, h):
        if (a[y].sum(axis=1) < dark * 3).mean() > share:
            return im.crop((0, 0, im.width, y))
    return im


def key(im, near=30.0, far=60.0, keep_largest=False, min_blob=400, holes=0.0, hue_shadow=35.0,
        gradient=False):
    """RGBA uint8 array of `im` with its flat border colour keyed out.

    The background is the region that touches the image border and stays within
    `far` of the border colour (flood fill), so paint inside the black outline
    that happens to be close to the key colour (brown wood on a plum key) stays.
    Alpha ramps from 0 at `near` to 1 at `far` on that region's rim.
    keep_largest: keep only the biggest object (and what touches it). Blobs
    under min_blob px are dropped (speckle, stray sparks). holes > 0: an
    enclosed key-coloured region larger than that share of the image (the sky
    seen between ribs) is background too. hue_shadow: a pixel darker than the
    key whose min(r, b) - g exceeds it is cast shadow too (plum shadow on a
    magenta key); None turns that off where warm paint (lit stone, lava) would
    be eaten. gradient: the key colour is read per row (row_colour), for a
    background that shades from top to bottom.
    """
    a = np.asarray(im.convert('RGB')).astype(np.float32)
    bg = row_colour(a) if gradient else border_colour(a)
    d = np.sqrt(((a - bg) ** 2).sum(axis=2))
    # a cast shadow is the key colour darkened: same chroma, less light
    lum = a.sum(axis=2) + 1.0
    chroma = a / lum[..., None]
    bg_lum = bg.sum(axis=-1) + 1.0
    cd = np.sqrt(((chroma - bg / np.expand_dims(bg_lum, -1)) ** 2).sum(axis=2))
    hue = np.minimum(a[..., 0], a[..., 2]) - a[..., 1]
    warm = (hue > hue_shadow) if hue_shadow is not None else np.zeros_like(cd, dtype=bool)
    shadow = (((cd < 0.06) | warm) & (lum < bg_lum) & (lum > bg_lum * 0.3))
    lab, _ = ndimage.label((d < far) | shadow)
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    edge = edge[edge > 0]
    back = np.isin(lab, edge)
    if holes > 0.0:
        # only true key colour: a darker warm face (lit stone, red lava) inside
        # the outline matches the shadow test but is paint, not a hole
        hl, _ = ndimage.label((d < far) & ~back)
        sizes = np.bincount(hl.ravel())
        big = np.nonzero(sizes > holes * hl.size)[0]
        back |= np.isin(hl, big[big > 0])
    alpha = np.where(back, np.clip((d - near) / (far - near), 0.0, 1.0), 1.0)
    alpha = np.where(back & shadow, 0.0, alpha)
    # pull the key colour out of the rim (alpha-unmix against bg)
    rim = back & (alpha > 0.0)
    k = np.where(rim, np.clip(alpha, 0.05, 1.0), 1.0)[..., None]
    rgb = np.where(rim[..., None], np.clip((a - bg * (1.0 - k)) / k, 0, 255), a)
    lab, n = ndimage.label(alpha > 0.5)
    if n:
        sizes = ndimage.sum(np.ones_like(lab), lab, index=range(1, n + 1))
        if keep_largest:
            big = int(np.argmax(sizes)) + 1
            keep = ndimage.binary_dilation(lab == big, iterations=3)
        else:
            small = [i + 1 for i, s in enumerate(sizes) if s < min_blob]
            keep = ~ndimage.binary_dilation(np.isin(lab, small), iterations=2)
        alpha = np.where(keep, alpha, 0.0)
    return np.dstack([rgb, alpha * 255.0]).astype(np.uint8)


def trim(rgba, pad=2):
    """Crop to the alpha box (+pad)."""
    ys, xs = np.nonzero(rgba[..., 3] > 8)
    if len(xs) == 0:
        return rgba
    y0, y1 = max(0, ys.min() - pad), min(rgba.shape[0], ys.max() + pad + 1)
    x0, x1 = max(0, xs.min() - pad), min(rgba.shape[1], xs.max() + pad + 1)
    return rgba[y0:y1, x0:x1]


def pieces(rgba, min_area=0.004, join=6):
    """Separate objects of a keyed sheet, left to right.

    Objects closer than `join` px are one piece; pieces smaller than min_area of
    the image are dropped.
    """
    mask = rgba[..., 3] > 40
    grown = ndimage.binary_dilation(mask, iterations=join)
    lab, n = ndimage.label(grown)
    out = []
    total = mask.size
    for i, sl in enumerate(ndimage.find_objects(lab)):
        if sl is None:
            continue
        sub = rgba[sl].copy()
        sub[..., 3] = np.where(lab[sl] == i + 1, sub[..., 3], 0)
        if (sub[..., 3] > 40).sum() < total * min_area:
            continue
        out.append((sl[1].start, trim(sub)))
    out.sort(key=lambda t: t[0])
    return [p for _, p in out]


def fit(rgba, max_w, max_h):
    """PIL RGBA image of `rgba` scaled down (LANCZOS) to fit max_w x max_h."""
    im = Image.fromarray(rgba, 'RGBA')
    k = min(max_w / im.width, max_h / im.height, 1.0)
    if k < 1.0:
        im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    return im
