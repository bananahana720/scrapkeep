// The parks' smoke column: a gas simulation on the GPU, baked as a looping flipbook lit from six
// sides with motion vectors. The game blends the six by where the sun is, warps each frame toward
// the next along the vectors, and leans the column with its own wind.
//
// The frame is a cone, not a box: every row spans the width the column has at that height, so the
// narrow foot gets the finest texels. Writes, into the folder given:
//   <name>_alpha.png   opacity, full size, one channel
//   <name>_lit_a.png   right, top, back lit, half size
//   <name>_lit_b.png   left, bottom, front lit, half size
//   <name>_motion.png  red right, green down, in frame widths and heights per frame, quarter size
// Needs a CUDA card. The same seed gives the same smoke.
//
//   bash sketches/core-loop/tools/smoke/bake.sh

#include <cuda_runtime.h>
#include <zlib.h>

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

// Cells across, across and up; a cell is CELL_M metres.
constexpr int NX = 240, NY = 240, NZ = 384;
constexpr float CELL_M = 1.4f;
constexpr int CELLS = NX * NY * NZ;

// The frame: the card's height, and its half width at the foot and per metre of height. The game
// reads the same three numbers.
constexpr float CARD_M = 520.0f;
constexpr float FOOT_HALF_M = 52.0f;
constexpr float SPREAD = 0.27f;

constexpr int TILE_W = 384, TILE_H = 768;
constexpr int FRAMES = 64, BLEND = 16, COLS = 8;
constexpr int WARMUP = 2400, STEPS_PER_FRAME = 1;
constexpr int SEED = 3;
// The longest motion a frame can store, in frame widths or heights.
constexpr float MOTION_MAX = 0.02f;

#define CHECK(call)                                                               \
	do {                                                                          \
		cudaError_t err_ = (call);                                                \
		if (err_ != cudaSuccess) {                                                \
			fprintf(stderr, "cuda %s at line %d\n", cudaGetErrorString(err_), __LINE__); \
			exit(1);                                                              \
		}                                                                         \
	} while (0)

__host__ __device__ inline int at(int x, int y, int z) { return (x * NY + y) * NZ + z; }
__device__ inline float clampf(float v, float lo, float hi) { return fminf(fmaxf(v, lo), hi); }
__device__ inline float mixf(float a, float b, float t) { return a + (b - a) * t; }
__device__ inline float smooth(float lo, float hi, float v) {
	float t = clampf((v - lo) / (hi - lo), 0.0f, 1.0f);
	return t * t * (3.0f - 2.0f * t);
}

__device__ inline float hash3(int x, int y, int z) {
	uint32_t h = (uint32_t)x * 374761393u + (uint32_t)y * 668265263u + (uint32_t)z * 2147483647u + SEED * 1274126177u;
	h = (h ^ (h >> 13)) * 1274126177u;
	return (float)(h ^ (h >> 16)) / 4294967295.0f;
}

__device__ inline float noise3(float x, float y, float z) {
	int ix = (int)floorf(x), iy = (int)floorf(y), iz = (int)floorf(z);
	float fx = x - ix, fy = y - iy, fz = z - iz;
	fx = fx * fx * (3 - 2 * fx);
	fy = fy * fy * (3 - 2 * fy);
	fz = fz * fz * (3 - 2 * fz);
	return mixf(mixf(mixf(hash3(ix, iy, iz), hash3(ix + 1, iy, iz), fx), mixf(hash3(ix, iy + 1, iz), hash3(ix + 1, iy + 1, iz), fx), fy),
			mixf(mixf(hash3(ix, iy, iz + 1), hash3(ix + 1, iy, iz + 1), fx), mixf(hash3(ix, iy + 1, iz + 1), hash3(ix + 1, iy + 1, iz + 1), fx), fy), fz);
}

__device__ inline float sample(const float *f, float x, float y, float z) {
	x = clampf(x, 0.0f, NX - 1.001f);
	y = clampf(y, 0.0f, NY - 1.001f);
	z = clampf(z, 0.0f, NZ - 1.001f);
	int ix = (int)x, iy = (int)y, iz = (int)z;
	float fx = x - ix, fy = y - iy, fz = z - iz;
	const float *p = f + at(ix, iy, iz);
	const int sx = NY * NZ, sy = NZ;
	return mixf(mixf(mixf(p[0], p[1], fz), mixf(p[sy], p[sy + 1], fz), fy),
			mixf(mixf(p[sx], p[sx + 1], fz), mixf(p[sx + sy], p[sx + sy + 1], fz), fy), fx);
}

#define EACH_CELL                                                   \
	int id = blockIdx.x * blockDim.x + threadIdx.x;                 \
	if (id >= CELLS) return;                                        \
	int z = id % NZ, y = (id / NZ) % NY, x = id / (NZ * NY);
#define RUN(kernel, ...) kernel<<<(CELLS + 255) / 256, 256>>>(__VA_ARGS__)

// The grid is staggered: u, v and w sit on a cell's low x, y and z faces, everything else at its
// middle. The floor is solid; the outermost cells on the other five sides are open air.
__device__ inline void velocity(const float *u, const float *v, const float *w, float x, float y, float z, float &a, float &b, float &c) {
	a = sample(u, x + 0.5f, y, z);
	b = sample(v, x, y + 0.5f, z);
	c = sample(w, x, y, z + 0.5f);
}

__device__ inline bool air(int x, int y, int z, int nx, int ny, int nz) { return x == 0 || y == 0 || x == nx - 1 || y == ny - 1 || z == nz - 1; }

// Hot sooty gas rises off a ragged burning patch whose lumps swell and fade: each swell is one
// billow. The jitter is what lets neighbouring billows roll into each other.
__global__ void feed(float *u, float *v, float *w, float *smoke, float *heat, int tick) {
	EACH_CELL
	if (z < 1 || z > 9) return;
	float dx = (x - NX * 0.5f) * CELL_M, dy = (y - NY * 0.5f) * CELL_M;
	float r = sqrtf(dx * dx + dy * dy);
	float t = tick * 0.035f;
	float ragged = noise3(x * 0.09f, y * 0.09f, t) * 0.65f + noise3(x * 0.21f, y * 0.21f, t * 2.3f) * 0.35f;
	float disc = smooth(1.0f, 0.65f, r / (26.0f + 22.0f * (noise3(x * 0.05f, y * 0.05f, t * 0.6f) - 0.3f)));
	float fuel = disc * smooth(0.34f, 0.72f, ragged);
	if (fuel <= 0.0f) return;
	smoke[id] = fmaxf(smoke[id], fuel);
	heat[id] = fmaxf(heat[id], fuel);
	u[id] = mixf(u[id], (noise3(x * 0.17f, y * 0.17f, t * 3.1f + 11) - 0.5f) * 1.2f, fuel * 0.2f);
	v[id] = mixf(v[id], (noise3(x * 0.17f, y * 0.17f, t * 3.1f + 47) - 0.5f) * 1.2f, fuel * 0.2f);
	w[id] = mixf(w[id], 0.45f, fuel * 0.25f);
}

__global__ void buoy(float *w, const float *smoke, const float *heat) {
	EACH_CELL
	if (z == 0) {
		w[id] = 0;
		return;
	}
	// Heat drives it off the fire; higher up the soot's own warmth keeps it climbing.
	float hot = 0.5f * (heat[id] + heat[id - 1]), soot = 0.5f * (smoke[id] + smoke[id - 1]);
	w[id] = (w[id] + 0.006f * hot + 0.0025f * smooth(0.05f, 0.4f, soot)) * 0.996f;
}

__global__ void curl(const float *u, const float *v, const float *w, float *cx, float *cy, float *cz, float *size) {
	EACH_CELL
	if (x < 2 || y < 2 || z < 2 || x > NX - 3 || y > NY - 3 || z > NZ - 3) {
		cx[id] = cy[id] = cz[id] = size[id] = 0;
		return;
	}
	const int sx = NY * NZ, sy = NZ;
	auto mid_u = [&](int i) { return 0.5f * (u[i] + u[i + sx]); };
	auto mid_v = [&](int i) { return 0.5f * (v[i] + v[i + sy]); };
	auto mid_w = [&](int i) { return 0.5f * (w[i] + w[i + 1]); };
	float a = 0.5f * ((mid_w(id + sy) - mid_w(id - sy)) - (mid_v(id + 1) - mid_v(id - 1)));
	float b = 0.5f * ((mid_u(id + 1) - mid_u(id - 1)) - (mid_w(id + sx) - mid_w(id - sx)));
	float c = 0.5f * ((mid_v(id + sx) - mid_v(id - sx)) - (mid_u(id + sy) - mid_u(id - sy)));
	cx[id] = a;
	cy[id] = b;
	cz[id] = c;
	size[id] = sqrtf(a * a + b * b + c * c);
}

// The push that keeps a whirl whirling, at a cell's middle.
__device__ inline void swirl(const float *cx, const float *cy, const float *cz, const float *size, int id, float &fx, float &fy, float &fz) {
	const int sx = NY * NZ, sy = NZ;
	float gx = size[id + sx] - size[id - sx], gy = size[id + sy] - size[id - sy], gz = size[id + 1] - size[id - 1];
	float len = sqrtf(gx * gx + gy * gy + gz * gz) + 1e-6f;
	gx /= len;
	gy /= len;
	gz /= len;
	const float k = 0.16f;
	fx = k * (gy * cz[id] - gz * cy[id]);
	fy = k * (gz * cx[id] - gx * cz[id]);
	fz = k * (gx * cy[id] - gy * cx[id]);
}

// Puts back the small whirls the grid smooths away: the cauliflower.
__global__ void confine(float *u, float *v, float *w, const float *cx, const float *cy, const float *cz, const float *size, const float *smoke) {
	EACH_CELL
	if (x < 3 || y < 3 || z < 3 || x > NX - 4 || y > NY - 4 || z > NZ - 4) return;
	// Only in the smoke: on clean air it would blow the grid's own noise up into a gale.
	float there = smooth(0.02f, 0.2f, smoke[id]);
	if (there <= 0.0f) return;
	const int sx = NY * NZ, sy = NZ;
	float ax, ay, az, bx, by, bz;
	swirl(cx, cy, cz, size, id, ax, ay, az);
	swirl(cx, cy, cz, size, id - sx, bx, by, bz);
	u[id] += 0.5f * (ax + bx) * there;
	swirl(cx, cy, cz, size, id - sy, bx, by, bz);
	v[id] += 0.5f * (ay + by) * there;
	swirl(cx, cy, cz, size, id - 1, bx, by, bz);
	w[id] += 0.5f * (az + bz) * there;
}

// What the pressure solve must remove: divergence, less the swelling of freshly burnt gas.
__global__ void divergence(const float *u, const float *v, const float *w, const float *heat, float *div) {
	EACH_CELL
	if (air(x, y, z, NX, NY, NZ)) {
		div[id] = 0;
		return;
	}
	const int sx = NY * NZ, sy = NZ;
	div[id] = u[id + sx] - u[id] + v[id + sy] - v[id] + w[id + 1] - w[id] - 0.004f * heat[id];
}

// The floor mirrors the pressure; open air holds it at nothing.
__device__ inline void around(const float *p, int x, int y, int z, int nx, int ny, int nz, float &sum, int &count) {
	int id = (x * ny + y) * nz + z;
	sum = p[id - ny * nz] + p[id + ny * nz] + p[id - nz] + p[id + nz] + p[id + 1];
	count = 5;
	if (z > 0) {
		sum += p[id - 1];
		count = 6;
	}
}

__global__ void relax(float *p, const float *rhs, int nx, int ny, int nz, float h2, int colour) {
	int n = blockIdx.x * blockDim.x + threadIdx.x;
	if (n >= nx * ny * (nz / 2)) return;
	int half = nz / 2;
	int y = (n / half) % ny, x = n / (half * ny);
	int z = (n % half) * 2 + ((x + y + colour) & 1);
	if (air(x, y, z, nx, ny, nz)) return;
	int id = (x * ny + y) * nz + z;
	float sum;
	int count;
	around(p, x, y, z, nx, ny, nz, sum, count);
	p[id] = (sum - h2 * rhs[id]) / count;
}

__global__ void residual(const float *p, const float *rhs, float *res, int nx, int ny, int nz, float h2) {
	int id = blockIdx.x * blockDim.x + threadIdx.x;
	if (id >= nx * ny * nz) return;
	int z = id % nz, y = (id / nz) % ny, x = id / (nz * ny);
	if (air(x, y, z, nx, ny, nz)) {
		res[id] = 0;
		return;
	}
	float sum;
	int count;
	around(p, x, y, z, nx, ny, nz, sum, count);
	res[id] = rhs[id] - (sum - count * p[id]) / h2;
}

// Each coarse cell stands for two by two by two of the finer grid.
__global__ void restrict_down(const float *fine, float *coarse, int nx, int ny, int nz) {
	int id = blockIdx.x * blockDim.x + threadIdx.x;
	if (id >= nx * ny * nz) return;
	int z = id % nz, y = (id / nz) % ny, x = id / (nz * ny);
	int fy = ny * 2, fz = nz * 2;
	float sum = 0;
	for (int c = 0; c < 8; c++) sum += fine[((2 * x + (c >> 2)) * fy + 2 * y + ((c >> 1) & 1)) * fz + 2 * z + (c & 1)];
	coarse[id] = sum * 0.125f;
}

__global__ void prolong_up(const float *coarse, float *fine, int nx, int ny, int nz) {
	int id = blockIdx.x * blockDim.x + threadIdx.x;
	if (id >= nx * ny * nz) return;
	int z = id % nz, y = (id / nz) % ny, x = id / (nz * ny);
	if (air(x, y, z, nx, ny, nz)) return;
	int cy = ny / 2, cz = nz / 2;
	fine[id] += coarse[((x / 2) * cy + y / 2) * cz + z / 2];
}

__global__ void gradient(float *u, float *v, float *w, const float *p) {
	EACH_CELL
	const int sx = NY * NZ, sy = NZ;
	if (x > 0) u[id] -= p[id] - p[id - sx];
	if (y > 0) v[id] -= p[id] - p[id - sy];
	if (z > 0) w[id] -= p[id] - p[id - 1];
	else w[id] = 0;
}

// Reads a field from where its value at (x, y, z) came from; (ox, oy, oz) is how far the field's
// values sit below a cell's middle.
__global__ void advect(const float *u, const float *v, const float *w, const float *src, float *dst, float ox, float oy, float oz, float sign) {
	EACH_CELL
	float a, b, c;
	velocity(u, v, w, x - ox, y - oy, z - oz, a, b, c);
	dst[id] = sample(src, x - sign * a, y - sign * b, z - sign * c);
}

// MacCormack: forth and back measures the blur, half of it is taken back out, and the result stays
// within what it was read from.
__global__ void correct(const float *u, const float *v, const float *w, const float *src, const float *there, const float *back, float *dst,
		float ox, float oy, float oz) {
	EACH_CELL
	float a, b, c;
	velocity(u, v, w, x - ox, y - oy, z - oz, a, b, c);
	float px = clampf(x - a, 0.0f, NX - 1.001f), py = clampf(y - b, 0.0f, NY - 1.001f), pz = clampf(z - c, 0.0f, NZ - 1.001f);
	const float *p = src + at((int)px, (int)py, (int)pz);
	const int sx = NY * NZ, sy = NZ;
	float lo = p[0], hi = p[0];
	const int corners[7] = {1, sy, sy + 1, sx, sx + 1, sx + sy, sx + sy + 1};
	for (int corner : corners) {
		lo = fminf(lo, p[corner]);
		hi = fmaxf(hi, p[corner]);
	}
	dst[id] = clampf(there[id] + 0.5f * (src[id] - back[id]), lo, hi);
}

// Nothing hugs the open sides, the head thins away before the top, and the open air there is kept
// still enough that it cannot wind itself up.
__global__ void settle(float *u, float *v, float *w, float *smoke, float *heat) {
	EACH_CELL
	float up = (float)z / NZ;
	float side = fminf((float)fminf(x, NX - 1 - x), (float)fminf(y, NY - 1 - y));
	float keep = smooth(2.0f, 14.0f, side);
	float calm = mixf(0.85f, 1.0f, smooth(2.0f, 24.0f, side)) * mixf(1.0f, 0.9f, smooth(0.92f, 1.0f, up));
	u[id] = clampf(u[id] * calm, -3.0f, 3.0f);
	v[id] = clampf(v[id] * calm, -3.0f, 3.0f);
	w[id] = clampf(w[id] * calm, -3.0f, 3.0f);
	smoke[id] *= keep * (1.0f - 0.0012f) * (1.0f - 0.03f * smooth(0.66f, 0.97f, up));
	heat[id] *= keep * 0.9975f;
	if (z == 0) smoke[id] = heat[id] = 0.0f;
}

struct Level {
	int nx, ny, nz;
	float h2;
	float *p, *rhs, *res;
};

static void smooth_level(const Level &l, int sweeps) {
	int n = l.nx * l.ny * (l.nz / 2);
	for (int i = 0; i < sweeps * 2; i++) relax<<<(n + 255) / 256, 256>>>(l.p, l.rhs, l.nx, l.ny, l.nz, l.h2, i & 1);
}

static void vcycle(std::vector<Level> &levels, int at_level) {
	Level &l = levels[at_level];
	if (at_level == (int)levels.size() - 1) {
		smooth_level(l, 30);
		return;
	}
	smooth_level(l, 2);
	int n = l.nx * l.ny * l.nz;
	residual<<<(n + 255) / 256, 256>>>(l.p, l.rhs, l.res, l.nx, l.ny, l.nz, l.h2);
	Level &c = levels[at_level + 1];
	int m = c.nx * c.ny * c.nz;
	restrict_down<<<(m + 255) / 256, 256>>>(l.res, c.rhs, c.nx, c.ny, c.nz);
	CHECK(cudaMemset(c.p, 0, m * sizeof(float)));
	vcycle(levels, at_level + 1);
	prolong_up<<<(n + 255) / 256, 256>>>(c.p, l.p, l.nx, l.ny, l.nz);
	smooth_level(l, 2);
}

// ---- Light --------------------------------------------------------------------------------------

__global__ void solid(const float *smoke, float *rho) {
	EACH_CELL
	// The thinnest smoke kept and where it is already solid: what gives each billow an edge.
	rho[id] = smooth(0.04f, 0.5f, smoke[id]);
}

// Optical depth between each cell and the side the light comes from, one line along `axis` each.
__global__ void depth_toward(const float *rho, float *out, int axis, int from_high, float per_cell) {
	int id = blockIdx.x * blockDim.x + threadIdx.x;
	int a = axis == 0 ? NY : NX, b = axis == 2 ? NY : NZ, length = axis == 0 ? NX : (axis == 1 ? NY : NZ);
	if (id >= a * b) return;
	int i = id / b, j = id % b;
	int stride = axis == 0 ? NY * NZ : (axis == 1 ? NZ : 1);
	int start = axis == 0 ? at(0, i, j) : (axis == 1 ? at(i, 0, j) : at(i, j, 0));
	float total = 0;
	for (int n = 0; n < length; n++) {
		int cell = start + (from_high ? length - 1 - n : n) * stride;
		float tau = rho[cell] * per_cell;
		out[cell] = total + tau * 0.5f;
		total += tau;
	}
}

// One straight path and a weaker, longer one standing in for light bounced inside the cloud.
__device__ inline float through(float d) { return 0.7f * expf(-d) + 0.3f * expf(-d * 0.14f); }

// One frame seen from the front: opacity, six lit (times opacity), and the screen motion.
__global__ void render(const float *rho, const float *const *depth, const float *u, const float *w, float *out, float per_cell) {
	int id = blockIdx.x * blockDim.x + threadIdx.x;
	if (id >= TILE_W * TILE_H) return;
	int px = id % TILE_W, py = id / TILE_W;
	float total[9] = {0};
	for (int s = 0; s < 4; s++) {
		float across = (px + 0.25f + 0.5f * (s & 1)) / TILE_W * 2.0f - 1.0f;
		float high = (1.0f - (py + 0.25f + 0.5f * (s >> 1)) / TILE_H) * CARD_M;
		float half = FOOT_HALF_M + SPREAD * high;
		float x = NX * 0.5f + across * half / CELL_M, z = high / CELL_M;
		if (x < 1 || x > NX - 2 || z > NZ - 2) continue;
		float clear = 1.0f, lit[6] = {0}, mx = 0, mz = 0, weight = 0;
		for (int step = 0; step < NY && clear > 0.004f; step++) {
			float y = step + 0.5f;
			float r = sample(rho, x, y, z);
			if (r <= 0.001f) continue;
			float a = 1.0f - expf(-r * per_cell);
			float share = clear * a;
			// right, left, top, bottom, front, back
			for (int d = 0; d < 6; d++) lit[d] += share * through(sample(depth[d], x, y, z));
			mx += share * sample(u, x + 0.5f, y, z);
			mz += share * sample(w, x, y, z + 0.5f);
			weight += share;
			clear *= 1.0f - a;
		}
		float opacity = 1.0f - clear;
		total[0] += opacity;
		if (weight > 1e-5f) {
			for (int d = 0; d < 6; d++) total[1 + d] += lit[d] / weight * opacity;
			float du = mx / weight, dw = mz / weight;
			// A cell that climbs also moves toward the middle of a frame that widens with height.
			total[7] += (du * CELL_M - across * SPREAD * dw * CELL_M) / (2.0f * half) * STEPS_PER_FRAME * opacity;
			total[8] += -dw * CELL_M / CARD_M * STEPS_PER_FRAME * opacity;
		}
	}
	for (int c = 0; c < 9; c++) out[c * TILE_W * TILE_H + id] = total[c] * 0.25f;
}

// ---- PNG ----------------------------------------------------------------------------------------

static void chunk(FILE *f, const char *tag, const std::vector<uint8_t> &data) {
	uint8_t head[4] = {(uint8_t)(data.size() >> 24), (uint8_t)(data.size() >> 16), (uint8_t)(data.size() >> 8), (uint8_t)data.size()};
	fwrite(head, 1, 4, f);
	std::vector<uint8_t> body(tag, tag + 4);
	body.insert(body.end(), data.begin(), data.end());
	fwrite(body.data(), 1, body.size(), f);
	uint32_t c = crc32(0, body.data(), body.size());
	uint8_t tail[4] = {(uint8_t)(c >> 24), (uint8_t)(c >> 16), (uint8_t)(c >> 8), (uint8_t)c};
	fwrite(tail, 1, 4, f);
}

static void write_png(const std::string &path, const std::vector<uint8_t> &pixels, int width, int height, int channels) {
	std::vector<uint8_t> raw;
	raw.reserve((size_t)height * (width * channels + 1));
	for (int y = 0; y < height; y++) {
		// The "up" filter: smoke changes little from row to row.
		raw.push_back(2);
		for (int i = 0; i < width * channels; i++) {
			size_t here = (size_t)y * width * channels + i;
			raw.push_back((uint8_t)(pixels[here] - (y ? pixels[here - width * channels] : 0)));
		}
	}
	uLongf size = compressBound(raw.size());
	std::vector<uint8_t> packed(size);
	compress2(packed.data(), &size, raw.data(), raw.size(), 9);
	packed.resize(size);
	FILE *f = fopen(path.c_str(), "wb");
	if (!f) {
		fprintf(stderr, "cannot write %s\n", path.c_str());
		exit(1);
	}
	const uint8_t magic[8] = {0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'};
	fwrite(magic, 1, 8, f);
	std::vector<uint8_t> ihdr = {(uint8_t)(width >> 24), (uint8_t)(width >> 16), (uint8_t)(width >> 8), (uint8_t)width,
			(uint8_t)(height >> 24), (uint8_t)(height >> 16), (uint8_t)(height >> 8), (uint8_t)height,
			8, (uint8_t)(channels == 1 ? 0 : 2), 0, 0, 0};
	chunk(f, "IHDR", ihdr);
	chunk(f, "IDAT", packed);
	chunk(f, "IEND", {});
	fclose(f);
}

static uint8_t byte_of(float v) { return (uint8_t)fminf(fmaxf(v * 255.0f + 0.5f, 0.0f), 255.0f); }

// Lays each frame into an atlas at 1/shrink size; `value` reads one full size texel.
template <typename F>
static void atlas(const std::string &path, int shrink, int channels, F value) {
	int w = TILE_W / shrink, h = TILE_H / shrink, rows = (FRAMES + COLS - 1) / COLS;
	std::vector<uint8_t> pixels((size_t)w * COLS * h * rows * channels);
	for (int f = 0; f < FRAMES; f++)
		for (int y = 0; y < h; y++)
			for (int x = 0; x < w; x++)
				for (int c = 0; c < channels; c++) {
					float sum = 0;
					for (int j = 0; j < shrink; j++)
						for (int i = 0; i < shrink; i++) sum += value(f, c, x * shrink + i, y * shrink + j);
					size_t at_px = ((size_t)((f / COLS) * h + y) * w * COLS + (f % COLS) * w + x) * channels + c;
					pixels[at_px] = byte_of(sum / (shrink * shrink));
				}
	write_png(path, pixels, w * COLS, h * rows, channels);
}

int main(int argc, char **argv) {
	if (argc < 3) {
		fprintf(stderr, "usage: column <out-dir> <name>\n");
		return 2;
	}
	std::string base = std::string(argv[1]) + "/" + argv[2];
	auto alloc = [] {
		float *p = nullptr;
		CHECK(cudaMalloc(&p, CELLS * sizeof(float)));
		CHECK(cudaMemset(p, 0, CELLS * sizeof(float)));
		return p;
	};
	float *u = alloc(), *v = alloc(), *w = alloc(), *smoke = alloc(), *heat = alloc();
	float *u2 = alloc(), *v2 = alloc(), *w2 = alloc(), *smoke2 = alloc(), *heat2 = alloc();
	float *there = alloc(), *back = alloc(), *scratch = alloc();
	std::vector<Level> levels;
	for (int k = 0; k < 5; k++) {
		Level l = {NX >> k, NY >> k, NZ >> k, (float)(1 << (2 * k)), nullptr, nullptr, nullptr};
		size_t bytes = (size_t)l.nx * l.ny * l.nz * sizeof(float);
		CHECK(cudaMalloc(&l.p, bytes));
		CHECK(cudaMalloc(&l.rhs, bytes));
		CHECK(cudaMalloc(&l.res, bytes));
		CHECK(cudaMemset(l.p, 0, bytes));
		levels.push_back(l);
	}

	auto carry = [&](float *&field, float *&spare) {
		RUN(advect, u, v, w, field, there, 0, 0, 0, 1.0f);
		RUN(advect, u, v, w, there, back, 0, 0, 0, -1.0f);
		RUN(correct, u, v, w, field, there, back, spare, 0, 0, 0);
		std::swap(field, spare);
	};
	auto step = [&](int tick) {
		RUN(feed, u, v, w, smoke, heat, tick);
		RUN(buoy, w, smoke, heat);
		RUN(curl, u, v, w, u2, v2, w2, scratch);
		RUN(confine, u, v, w, u2, v2, w2, scratch, smoke);
		RUN(divergence, u, v, w, heat, levels[0].rhs);
		for (int cycle = 0; cycle < 2; cycle++) vcycle(levels, 0);
		RUN(gradient, u, v, w, levels[0].p);
		// The velocity carries itself, each part read through the same unmoved field, with a plain look
		// back: its slight smoothing is what keeps the air quiet.
		float *parts[3] = {u, v, w}, *out[3] = {u2, v2, w2};
		for (int c = 0; c < 3; c++) {
			float ox = c == 0 ? 0.5f : 0.0f, oy = c == 1 ? 0.5f : 0.0f, oz = c == 2 ? 0.5f : 0.0f;
			RUN(advect, u, v, w, parts[c], out[c], ox, oy, oz, 1.0f);
		}
		std::swap(u, u2);
		std::swap(v, v2);
		std::swap(w, w2);
		carry(smoke, smoke2);
		carry(heat, heat2);
		RUN(settle, u, v, w, smoke, heat);
	};

	int tick = 0;
	for (; tick < WARMUP; tick++) {
		step(tick);
	}

	const float **depth_table = nullptr;
	CHECK(cudaMalloc(&depth_table, 6 * sizeof(float *)));
	const size_t texels = TILE_W * TILE_H;
	float *tile = nullptr;
	CHECK(cudaMalloc(&tile, texels * 9 * sizeof(float)));
	std::vector<std::vector<float>> book(FRAMES + BLEND, std::vector<float>(texels * 9));
	// Optical depth of one cell of solid smoke.
	const float per_cell = 0.34f;
	for (int frame = 0; frame < FRAMES + BLEND; frame++) {
		// The light is worked out in buffers that every step fills before it reads them, so it costs
		// no memory of its own.
		float *rho = u2, *depth[6] = {v2, w2, smoke2, heat2, there, back};
		CHECK(cudaMemcpy(depth_table, depth, 6 * sizeof(float *), cudaMemcpyHostToDevice));
		RUN(solid, smoke, rho);
		const int axis[6] = {0, 0, 2, 2, 1, 1}, from_high[6] = {1, 0, 1, 0, 0, 1};
		for (int d = 0; d < 6; d++) {
			int lines = (axis[d] == 0 ? NY : NX) * (axis[d] == 2 ? NY : NZ);
			depth_toward<<<(lines + 255) / 256, 256>>>(rho, depth[d], axis[d], from_high[d], per_cell);
		}
		render<<<(texels + 255) / 256, 256>>>(rho, depth_table, u, w, tile, per_cell);
		CHECK(cudaDeviceSynchronize());
		CHECK(cudaGetLastError());
		CHECK(cudaMemcpy(book[frame].data(), tile, texels * 9 * sizeof(float), cudaMemcpyDeviceToHost));
		for (int s = 0; s < STEPS_PER_FRAME; s++) step(tick++);
	}
	// The next loop's frames blended back into the first ones close the flipbook.
	for (int f = 0; f < BLEND; f++) {
		float share = (float)f / BLEND;
		for (size_t i = 0; i < texels * 9; i++) book[f][i] = book[f + FRAMES][i] * (1 - share) + book[f][i] * share;
	}

	// Empty air takes the frame's mean light, so a filtered edge stays the smoke's colour.
	std::vector<std::vector<float>> mean(FRAMES, std::vector<float>(6, 0));
	double opaque = 0, moved = 0;
	for (int f = 0; f < FRAMES; f++) {
		double sum[7] = {0};
		for (size_t i = 0; i < texels; i++)
			for (int c = 0; c < 7; c++) sum[c] += book[f][c * texels + i];
		for (int d = 0; d < 6; d++) mean[f][d] = (float)(sum[1 + d] / fmax(sum[0], 1e-5));
		opaque += sum[0] / texels;
		for (size_t i = 0; i < texels; i++)
			moved = fmax(moved, fmax(fabsf(book[f][7 * texels + i]), fabsf(book[f][8 * texels + i])) / fmax(book[f][i], 0.05f));
	}

	auto lit = [&](int f, int d, int x, int y) {
		size_t i = (size_t)y * TILE_W + x;
		float opacity = book[f][i];
		return (book[f][(1 + d) * texels + i] + mean[f][d] * 0.02f) / (opacity + 0.02f);
	};
	atlas(base + "_alpha.png", 1, 1, [&](int f, int, int x, int y) {
		// A soft frame edge, so a card never shows where the box stopped.
		float ax = 1.0f - fabsf((x + 0.5f) / TILE_W * 2.0f - 1.0f), ay = (y + 0.5f) / TILE_H;
		return book[f][(size_t)y * TILE_W + x] * fminf(ax * 7.0f, 1.0f) * fminf(ay * 12.0f, 1.0f);
	});
	atlas(base + "_lit_a.png", 2, 3, [&](int f, int c, int x, int y) {
		const int pick[3] = {0, 2, 5};
		return lit(f, pick[c], x, y);
	});
	atlas(base + "_lit_b.png", 2, 3, [&](int f, int c, int x, int y) {
		const int pick[3] = {1, 3, 4};
		return lit(f, pick[c], x, y);
	});
	atlas(base + "_motion.png", 4, 3, [&](int f, int c, int x, int y) {
		if (c == 2) return 0.0f;
		size_t i = (size_t)y * TILE_W + x;
		return 0.5f + 0.5f * book[f][(7 + c) * texels + i] / fmaxf(book[f][i], 0.05f) / MOTION_MAX;
	});
	printf("SMOKE wrote %s, mean opacity %.3f, fastest motion %.4f of %.4f\n", base.c_str(), opaque / FRAMES, moved, MOTION_MAX);
	return 0;
}
