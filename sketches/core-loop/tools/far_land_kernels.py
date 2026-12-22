"""Compiled inner loops of far_land.py: water, failing slopes, triangles, shadows."""

import numba as nb
import numpy as np


@nb.njit(cache=True)
def _push(heap_h, heap_i, n, h, i):
    k = n
    while k > 0:
        up = (k - 1) >> 1
        if heap_h[up] <= h:
            break
        heap_h[k], heap_i[k] = heap_h[up], heap_i[up]
        k = up
    heap_h[k], heap_i[k] = h, i
    return n + 1


@nb.njit(cache=True)
def _pop(heap_h, heap_i, n):
    top = heap_i[0]
    n -= 1
    h, i = heap_h[n], heap_i[n]
    k = 0
    while True:
        c = 2 * k + 1
        if c >= n:
            break
        if c + 1 < n and heap_h[c + 1] < heap_h[c]:
            c += 1
        if heap_h[c] >= h:
            break
        heap_h[k], heap_i[k] = heap_h[c], heap_i[c]
        k = c
    heap_h[k], heap_i[k] = h, i
    return top, n


@nb.njit(cache=True)
def route(h, base, jitter):
    """Priority flood from the base-level cells. Gives each cell the cell it drains
    to and an order in which every receiver comes before its donors."""
    ny, nx = h.shape
    n = ny * nx
    flat = h.ravel()
    filled = np.empty(n, np.float32)
    to = np.full(n, -1, np.int32)
    order = np.empty(n, np.int32)
    seen = np.zeros(n, np.uint8)
    hh = np.empty(n + 1, np.float32)
    hi = np.empty(n + 1, np.int32)
    m = 0
    for i in range(n):
        if base.ravel()[i]:
            seen[i] = 1
            filled[i] = flat[i]
            m = _push(hh, hi, m, flat[i], i)
    k = 0
    while m > 0:
        c, m = _pop(hh, hi, m)
        order[k] = c
        k += 1
        y, x = c // nx, c % nx
        for dy in range(-1, 2):
            for dx in range(-1, 2):
                if dx == 0 and dy == 0:
                    continue
                yy, xx = y + dy, x + dx
                if yy < 0 or xx < 0 or yy >= ny or xx >= nx:
                    continue
                j = yy * nx + xx
                if seen[j]:
                    continue
                seen[j] = 1
                to[j] = c
                filled[j] = max(flat[j], filled[c] + 1e-3)
                m = _push(hh, hi, m, filled[j] + jitter.ravel()[j], j)
    return to, order[:k], filled


@nb.njit(cache=True)
def gather(filled, to, order, dx, jitter):
    """Like steepest, but water only goes to a cell that comes earlier in the order, so all of it
    reaches the sea and channels grow. steepest loses water on flats, which keeps walls whole."""
    ny, nx = filled.shape
    flat, shake = filled.ravel(), jitter.ravel()
    rank = np.full(flat.size, flat.size, np.int32)
    for q in range(order.size):
        rank[order[q]] = q
    out = to.copy()
    for y in range(1, ny - 1):
        for x in range(1, nx - 1):
            c = y * nx + x
            if to[c] < 0:
                continue
            best = 0.0
            for dy in range(-1, 2):
                for dxx in range(-1, 2):
                    j = c + dy * nx + dxx
                    if j == c or rank[j] >= rank[c]:
                        continue
                    s = (flat[c] - flat[j]) / (1.41421 if dxx != 0 and dy != 0 else 1.0)
                    s *= 1.0 + 0.55 * shake[(j * 7 + c) % shake.size]
                    if s > best:
                        best = s
                        out[c] = j
    return out


@nb.njit(cache=True)
def steepest(filled, to, dx, jitter):
    ny, nx = filled.shape
    flat = filled.ravel()
    out = to.copy()
    for y in range(1, ny - 1):
        for x in range(1, nx - 1):
            c = y * nx + x
            if to[c] < 0:
                continue
            best = 0.0
            for dy in range(-1, 2):
                for dxx in range(-1, 2):
                    if dxx == 0 and dy == 0:
                        continue
                    j = c + dy * nx + dxx
                    s = (flat[c] - flat[j]) / (1.41421 if dxx != 0 and dy != 0 else 1.0)
                    s *= 1.0 + 0.55 * jitter.ravel()[(j * 7 + c) % jitter.size]
                    if s > best:
                        best = s
                        out[c] = j
    return out


@nb.njit(cache=True)
def incise(h, to, order, hard, dx, dt, k_soft, fixed, power, spring):
    """Implicit stream power: water cuts soft beds fast and hard beds slowly."""
    ny, nx = h.shape
    flat = h.ravel()
    area = np.full(ny * nx, dx * dx, np.float64)
    for q in range(order.size - 1, -1, -1):
        c = order[q]
        if to[c] >= 0:
            area[to[c]] += area[c]
    for c in order:
        r = to[c]
        if r < 0 or fixed.ravel()[c]:
            continue
        if flat[c] <= flat[r]:
            continue
        ay, ax = abs(c // nx - r // nx), abs(c % nx - r % nx)
        d = dx * (1.41421 if ay and ax else 1.0)
        k = k_soft * (1.0 - 0.90 * hard.ravel()[c])
        f = k * dt * max(area[c] - spring, 0.0) ** power / d
        flat[c] = (flat[c] + f * flat[r]) / (1.0 + f)
    return area.astype(np.float32).reshape(ny, nx)


@nb.njit(cache=True, parallel=True)
def fail(h, soft_debris, limit, dx, rate, fixed, out_h, out_s):
    """Slopes steeper than their bed can hold shed rubble to the cells below."""
    ny, nx = h.shape
    for y in nb.prange(1, ny - 1):
        for x in range(1, nx - 1):
            gain = 0.0
            loss = 0.0
            for dy in range(-1, 2):
                for dxx in range(-1, 2):
                    if dxx == 0 and dy == 0:
                        continue
                    d = dx * (1.41421 if dxx != 0 and dy != 0 else 1.0)
                    o = h[y + dy, x + dxx]
                    drop = h[y, x] - o
                    if drop > 0:
                        over = drop - limit[y, x] * d
                        if over > 0:
                            loss += over
                    else:
                        over = -drop - limit[y + dy, x + dxx] * d
                        if over > 0:
                            gain += over
            if fixed[y, x]:
                out_h[y, x] = h[y, x]
                out_s[y, x] = soft_debris[y, x]
                continue
            # Part of the rock leaves as dust and flood load. The rest stays as a skirt.
            move = rate * (0.78 * gain - loss)
            out_h[y, x] = h[y, x] + move
            out_s[y, x] = max(0.0, soft_debris[y, x] + move)


@nb.njit(cache=True)
def _circum(ax, ay, bx, by, cx, cy, px, py):
    dx, dy, ex, ey, fx, fy = ax - px, ay - py, bx - px, by - py, cx - px, cy - py
    ap, bp, cp = dx * dx + dy * dy, ex * ex + ey * ey, fx * fx + fy * fy
    return dx * (ey * cp - bp * fy) - dy * (ex * cp - bp * fx) + ap * (ex * fy - ey * fx) < 0


@nb.njit(cache=True)
def _scan(h, weight, x0, y0, x1, y1, x2, y2):
    """The grid point inside a triangle where the flat face misses the land most."""
    ny, nx = h.shape
    lox, hix = max(0, min(x0, x1, x2)), min(nx - 1, max(x0, x1, x2))
    loy, hiy = max(0, min(y0, y1, y2)), min(ny - 1, max(y0, y1, y2))
    area = (x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0)
    if area == 0:
        return -1.0, 0, 0
    h0, h1, h2 = h[y0, x0], h[y1, x1], h[y2, x2]
    best, bx, by = 0.0, 0, 0
    s = 1.0 / area
    for y in range(loy, hiy + 1):
        for x in range(lox, hix + 1):
            w1 = ((x - x0) * (y2 - y0) - (y - y0) * (x2 - x0)) * s
            w2 = ((x1 - x0) * (y - y0) - (y1 - y0) * (x - x0)) * s
            w0 = 1.0 - w1 - w2
            if w0 < -1e-6 or w1 < -1e-6 or w2 < -1e-6:
                continue
            e = abs(w0 * h0 + w1 * h1 + w2 * h2 - h[y, x]) * weight[y, x]
            if weight[y, x] < 0:
                e = 1e9  # this point must be in the net
            if e > best:
                if (x == x0 and y == y0) or (x == x1 and y == y1) or (x == x2 and y == y2):
                    continue
                best, bx, by = e, x, y
    return best, bx, by


@nb.njit(cache=True)
def triangulate(h, weight, points_max, error_min):
    """Greedy insertion into a Delaunay net (Garland and Heckbert): the worst point goes in next."""
    ny, nx = h.shape
    tm = points_max * 2 + 64
    px, py = np.empty(points_max + 8, np.int32), np.empty(points_max + 8, np.int32)
    tri = np.empty(tm * 3, np.int32)
    half = np.full(tm * 3, -1, np.int32)
    err = np.empty(tm, np.float32)
    ex, ey = np.empty(tm, np.int32), np.empty(tm, np.int32)
    heap = np.empty(tm, np.int32)
    where = np.full(tm, -1, np.int32)
    size = 0
    for i, (x, y) in enumerate(((0, 0), (nx - 1, 0), (0, ny - 1), (nx - 1, ny - 1))):
        px[i], py[i] = x, y
    pn = 4
    tri[0], tri[1], tri[2] = 3, 0, 2
    tri[3], tri[4], tri[5] = 0, 3, 1
    half[0], half[3] = 3, 0
    tn = 2
    fresh = np.empty(4096, np.int32)
    stack = np.empty(8192, np.int32)
    fresh[0], fresh[1] = 0, 1
    fn = 2
    while True:
        for q in range(fn):
            t = fresh[q]
            a, b, c = tri[3 * t], tri[3 * t + 1], tri[3 * t + 2]
            e, x, y = _scan(h, weight, px[a], py[a], px[b], py[b], px[c], py[c])
            err[t], ex[t], ey[t] = e, x, y
            k = where[t]
            if k < 0:
                k = size
                heap[k] = t
                where[t] = k
                size += 1
            while k > 0:
                up = (k - 1) >> 1
                if err[heap[up]] >= err[heap[k]]:
                    break
                heap[up], heap[k] = heap[k], heap[up]
                where[heap[up]], where[heap[k]] = up, k
                k = up
            while True:
                c2 = 2 * k + 1
                if c2 >= size:
                    break
                if c2 + 1 < size and err[heap[c2 + 1]] > err[heap[c2]]:
                    c2 += 1
                if err[heap[c2]] <= err[heap[k]]:
                    break
                heap[c2], heap[k] = heap[k], heap[c2]
                where[heap[c2]], where[heap[k]] = c2, k
                k = c2
        fn = 0
        t = heap[0]
        if err[t] <= error_min or pn >= points_max:
            break
        x, y = ex[t], ey[t]
        p = pn
        px[p], py[p] = x, y
        pn += 1
        e0, e1, e2 = 3 * t, 3 * t + 1, 3 * t + 2
        a, b, c = tri[e0], tri[e1], tri[e2]
        ha, hb, hc = half[e0], half[e1], half[e2]
        flat = -1
        for e, u, v in ((e0, a, b), (e1, b, c), (e2, c, a)):
            if (px[u] - x) * (py[v] - y) - (py[u] - y) * (px[v] - x) == 0:
                flat = e
        sn = 0
        if flat < 0:
            n0, n1 = tn, tn + 1
            tn += 2
            tri[e0], tri[e1], tri[e2] = a, b, p
            tri[3 * n0], tri[3 * n0 + 1], tri[3 * n0 + 2] = b, c, p
            tri[3 * n1], tri[3 * n1 + 1], tri[3 * n1 + 2] = c, a, p
            half[e0] = ha
            half[3 * n0] = hb
            if hb >= 0:
                half[hb] = 3 * n0
            half[3 * n1] = hc
            if hc >= 0:
                half[hc] = 3 * n1
            half[e1], half[3 * n0 + 2] = 3 * n0 + 2, e1
            half[3 * n0 + 1], half[3 * n1 + 2] = 3 * n1 + 2, 3 * n0 + 1
            half[3 * n1 + 1], half[e2] = e2, 3 * n1 + 1
            fresh[0], fresh[1], fresh[2] = t, n0, n1
            fn = 3
            stack[0], stack[1], stack[2] = e0, 3 * n0, 3 * n1
            sn = 3
        else:
            f0 = flat
            f1 = 3 * t + (f0 - 3 * t + 1) % 3
            f2 = 3 * t + (f0 - 3 * t + 2) % 3
            u, v, w = tri[f0], tri[f1], tri[f2]
            hv, hw, opp = half[f1], half[f2], half[f0]
            n0 = tn
            tn += 1
            tri[3 * t], tri[3 * t + 1], tri[3 * t + 2] = w, u, p
            tri[3 * n0], tri[3 * n0 + 1], tri[3 * n0 + 2] = v, w, p
            half[3 * t] = hw
            if hw >= 0:
                half[hw] = 3 * t
            half[3 * n0] = hv
            if hv >= 0:
                half[hv] = 3 * n0
            half[3 * t + 2], half[3 * n0 + 1] = 3 * n0 + 1, 3 * t + 2
            fresh[0], fresh[1] = t, n0
            fn = 2
            stack[0], stack[1] = 3 * t, 3 * n0
            sn = 2
            if opp < 0:
                half[3 * t + 1] = -1
                half[3 * n0 + 2] = -1
            else:
                s = opp // 3
                g1 = 3 * s + (opp - 3 * s + 1) % 3
                g2 = 3 * s + (opp - 3 * s + 2) % 3
                z = tri[g2]
                hz1, hz2 = half[g1], half[g2]
                n1 = tn
                tn += 1
                # The far triangle was v, u, z across the shared edge.
                tri[3 * s], tri[3 * s + 1], tri[3 * s + 2] = u, z, p
                tri[3 * n1], tri[3 * n1 + 1], tri[3 * n1 + 2] = z, v, p
                half[3 * s] = hz1
                if hz1 >= 0:
                    half[hz1] = 3 * s
                half[3 * n1] = hz2
                if hz2 >= 0:
                    half[hz2] = 3 * n1
                half[3 * s + 1], half[3 * n1 + 2] = 3 * n1 + 2, 3 * s + 1
                half[3 * t + 1], half[3 * s + 2] = 3 * s + 2, 3 * t + 1
                half[3 * n0 + 2], half[3 * n1 + 1] = 3 * n1 + 1, 3 * n0 + 2
                fresh[2], fresh[3] = s, n1
                fn = 4
                stack[2], stack[3] = 3 * s, 3 * n1
                sn = 4
        while sn > 0:
            sn -= 1
            e = stack[sn]
            o = half[e]
            if o < 0:
                continue
            t1, t2 = e // 3, o // 3
            e_n, e_p = 3 * t1 + (e + 1) % 3, 3 * t1 + (e + 2) % 3
            o_n, o_p = 3 * t2 + (o + 1) % 3, 3 * t2 + (o + 2) % 3
            u, v, q0, q1 = tri[e], tri[e_n], tri[e_p], tri[o_p]
            if not _circum(px[u], py[u], px[v], py[v], px[q0], py[q0], px[q1], py[q1]):
                continue
            # Flip edge u-v to q1-q0. The new point stays at q0.
            hen, hep, hon, hop = half[e_n], half[e_p], half[o_n], half[o_p]
            tri[3 * t1], tri[3 * t1 + 1], tri[3 * t1 + 2] = u, q1, q0
            tri[3 * t2], tri[3 * t2 + 1], tri[3 * t2 + 2] = q1, v, q0
            half[3 * t1] = hon
            if hon >= 0:
                half[hon] = 3 * t1
            half[3 * t1 + 1], half[3 * t2 + 2] = 3 * t2 + 2, 3 * t1 + 1
            half[3 * t1 + 2] = hep
            if hep >= 0:
                half[hep] = 3 * t1 + 2
            half[3 * t2] = hop
            if hop >= 0:
                half[hop] = 3 * t2
            half[3 * t2 + 1] = hen
            if hen >= 0:
                half[hen] = 3 * t2 + 1
            new = True
            for q in range(fn):
                if fresh[q] == t2:
                    new = False
            if new and fn < fresh.size:
                fresh[fn] = t2
                fn += 1
            stack[sn], stack[sn + 1] = 3 * t1, 3 * t2
            sn += 2
    return px[:pn].copy(), py[:pn].copy(), tri[:3 * tn].copy(), err[heap[0]]


@nb.njit(cache=True, parallel=True, fastmath=True)
def horizon(h, dx, sx, sz, reach, start):
    """Tangent of the highest land seen from each cell toward (sx, sz)."""
    ny, nx = h.shape
    out = np.zeros((ny, nx), np.float32)
    for y in nb.prange(ny):
        for x in range(nx):
            best, d, own = -1.0, start, h[y, x]
            while d < reach:
                gx, gy = x + sx * d / dx, y + sz * d / dx
                if gx < 0 or gy < 0 or gx >= nx - 1 or gy >= ny - 1:
                    break
                i, j = int(gx), int(gy)
                u, v = gx - i, gy - j
                g = (h[j, i] * (1 - u) + h[j, i + 1] * u) * (1 - v) + (h[j + 1, i] * (1 - u) + h[j + 1, i + 1] * u) * v
                t = (g - own) / d
                if t > best:
                    best = t
                d += max(dx * 0.7, d * 0.035)
            out[y, x] = best
    return out
