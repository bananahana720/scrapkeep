// Minimal C++17 GDExtension horde stepper for Scrapkeep (Lane 3 Option B).
// Uses Godot 4.7.2's C gdextension_interface.h directly (zero godot-cpp dependency).

#include "gdextension_interface.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <memory>
#include <type_traits>
#include <unordered_map>
#include <vector>

void refuse_tool_start_on_real_saves(); // save_lock.cpp

namespace {

// Exact bit flags matched to sketches/core-loop/src/combat/enemy.gd
constexpr int32_t FLAG_ALIVE           = 1 << 0;
constexpr int32_t FLAG_PRIORITY        = 1 << 1;
constexpr int32_t FLAG_STD_FAR         = 1 << 2;
constexpr int32_t FLAG_CHASER          = 1 << 3;
constexpr int32_t FLAG_SWARM           = 1 << 4;
constexpr int32_t FLAG_CROWD_STEER     = 1 << 5;
constexpr int32_t FLAG_STEERS_MESH     = 1 << 6;
constexpr int32_t FLAG_FLAT_PARENT     = 1 << 7;
constexpr int32_t FLAG_FLANKER         = 1 << 8;
constexpr int32_t FLAG_BATCHED         = 1 << 9;
constexpr int32_t FLAG_CLIPS_READY     = 1 << 10;
constexpr int32_t FLAG_CAN_FAST        = 1 << 11;
constexpr int32_t FLAG_PROXIED         = 1 << 12;
constexpr int32_t FLAG_BAITED          = 1 << 13;
constexpr int32_t FLAG_SOAKED          = 1 << 14;
constexpr int32_t FLAG_FROZEN          = 1 << 15;
constexpr int32_t FLAG_CHASER_CHASE    = 1 << 16;
constexpr int32_t FLAG_CHASER_LUNGE    = 1 << 17;
constexpr int32_t FLAG_CAN_RALLY       = 1 << 18;
constexpr int32_t FLAG_CUSTOM_PROXY_XF = 1 << 19;
constexpr int32_t FLAG_HAS_TERRAIN     = 1 << 20;
constexpr int32_t FLAG_ON_FLOOR        = 1 << 21;
constexpr int32_t FLAG_PLAYER_TARGET   = 1 << 22;
constexpr int32_t FLAG_FLOW_LIVE       = 1 << 23;
constexpr int32_t FLAG_HAS_MOVE_IDX    = 1 << 24;
constexpr int32_t FLAG_CUSTOM_MID      = 1 << 25;
constexpr int32_t FLAG_HOVER_FAR       = 1 << 26;

constexpr uint8_t TIER_NEAR = 0;
constexpr uint8_t TIER_MID  = 1;
constexpr uint8_t TIER_FAR  = 2;

constexpr float FAR_SPEED             = 4.5f;
constexpr float GRAVITY               = 26.0f;
constexpr float CELL_SIZE             = 8.0f;
constexpr float INV_CELL              = 1.0f / CELL_SIZE;
constexpr int32_t HASH_BUCKETS        = 256;
constexpr int32_t HASH_MASK           = HASH_BUCKETS - 1;
constexpr double CHASER_ROW_DEPTH     = 2.6;
constexpr double CHASER_SHOULDER      = 1.05;
constexpr double CHASER_SHOULDER_SRCH = 5.4;
constexpr double CHASER_PROXY_SPACING = 2.65;
constexpr int32_t CHASER_FAR_TICKS    = 16;
constexpr double SWARM_HOVER          = 0.3;
constexpr double SWARM_HOVER_HIGH     = 3.4;
constexpr double SWARM_CLIMB          = 6.0;
constexpr float SWARM_SLOT_GAIN       = 5.0f;
constexpr float SWARM_MAX_SPEED       = 26.0f;
constexpr double SWARM_FOLLOW_GAP     = 4.5;
constexpr double SWARM_FOLLOW_CLOSE   = 2.5;
constexpr int32_t SWARM_STATE_DIVING  = 2;
constexpr int32_t SWARM_STATE_SCAT    = 3;
constexpr float WINCH_HOVER           = 5.5f;
constexpr float WINCH_CLIMB           = 4.0f;
constexpr float NEAR_MAX_SLOPE        = 1.7320508f;
constexpr float PI_F                  = 3.14159265358979323846f;
constexpr double DEG_D = 3.14159265358979323846 / 180.0;
constexpr double TAU_D                = 6.28318530717958647692;

// Event codes returned to GDScript as [index_or_bid, code] pairs
constexpr int32_t EVT_NEAR_NATIVE_DUE    = 1;
constexpr int32_t EVT_NEAR_DUE           = 2;
constexpr int32_t EVT_NEAR_SLOPE_FB      = 3;
constexpr int32_t EVT_SYNC_RATE          = 4;
constexpr int32_t EVT_LOD_DUE            = 5;
constexpr int32_t EVT_SWARM_DUE          = 6;
constexpr int32_t EVT_MID_CUSTOM         = 7;
constexpr int32_t EVT_CUSTOM_TARGET      = 8;
constexpr int32_t EVT_SOAKED             = 9;
constexpr int32_t EVT_FLASH_PAINT        = 10;
constexpr int32_t EVT_YAW_CUSTOM         = 11;
constexpr int32_t EVT_RELOCATE           = 12;
constexpr int32_t EVT_MM_CUSTOM          = 13;
constexpr int32_t EVT_BATCH_DIRTY        = 14;
constexpr int32_t EVT_NODE_DEAD          = 15;

// Opaque Godot float_64 built-in storage structs (verified via --dump-extension-api)
struct GDStringName { uint64_t data = 0; };
struct GDString { uint64_t data = 0; };
struct GDArray { uint64_t data = 0; };
struct GDPackedArray { uint64_t data[2] = {0, 0}; };
struct GDVector3 { float x, y, z; };
struct GDVector2 { float x, y; };

struct Api {
	GDExtensionInterfaceStringNameNewWithLatin1Chars sn_new_latin1 = nullptr;
	GDExtensionInterfaceStringNewWithLatin1Chars str_new_latin1 = nullptr;
	GDExtensionInterfaceVariantGetPtrDestructor get_destructor = nullptr;
	GDExtensionInterfaceVariantGetPtrConstructor get_constructor = nullptr;
	GDExtensionInterfaceVariantGetPtrBuiltinMethod get_builtin_method = nullptr;
	GDExtensionInterfaceGetVariantFromTypeConstructor get_to_variant = nullptr;
	GDExtensionInterfaceGetVariantToTypeConstructor get_from_variant = nullptr;
	GDExtensionInterfaceVariantDestroy variant_destroy = nullptr;
	GDExtensionInterfaceVariantGetType variant_get_type = nullptr;
	GDExtensionInterfacePackedFloat32ArrayOperatorIndex pfa_index = nullptr;
	GDExtensionInterfacePackedFloat32ArrayOperatorIndexConst pfa_index_const = nullptr;
	GDExtensionInterfacePackedFloat64ArrayOperatorIndex pf64_index = nullptr;
	GDExtensionInterfacePackedFloat64ArrayOperatorIndexConst pf64_index_const = nullptr;
	GDExtensionInterfacePackedInt32ArrayOperatorIndex pia_index = nullptr;
	GDExtensionInterfacePackedInt32ArrayOperatorIndexConst pia_index_const = nullptr;
	GDExtensionInterfacePackedByteArrayOperatorIndexConst pba_index_const = nullptr;
	GDExtensionInterfaceArrayOperatorIndex array_index = nullptr;
	GDExtensionInterfaceClassdbConstructObject3 construct_obj3 = nullptr;
	GDExtensionInterfaceClassdbGetMethodBind get_method_bind = nullptr;
	GDExtensionInterfaceClassdbRegisterExtensionClass6 register_class6 = nullptr;
	GDExtensionInterfaceClassdbRegisterExtensionClassMethod register_method = nullptr;
	GDExtensionInterfaceObjectSetInstance object_set_instance = nullptr;
	GDExtensionInterfaceObjectSetInstanceBinding object_set_binding = nullptr;
	GDExtensionInterfaceObjectGetInstanceFromId object_from_id = nullptr;
	GDExtensionInterfaceObjectMethodBindPtrcall ptrcall = nullptr;

	// Cached built-in type helpers
	GDExtensionPtrDestructor dtor_sn = nullptr;
	GDExtensionPtrDestructor dtor_str = nullptr;
	GDExtensionPtrDestructor dtor_arr = nullptr;
	GDExtensionPtrDestructor dtor_pfa = nullptr;
	GDExtensionPtrDestructor dtor_pf64 = nullptr;
	GDExtensionPtrDestructor dtor_pia = nullptr;
	GDExtensionPtrDestructor dtor_pba = nullptr;

	GDExtensionPtrConstructor ctor_pfa_default = nullptr;
	GDExtensionPtrConstructor ctor_pf64_default = nullptr;
	GDExtensionPtrConstructor ctor_pia_default = nullptr;

	GDExtensionPtrBuiltInMethod arr_size = nullptr;
	GDExtensionPtrBuiltInMethod pfa_size = nullptr;
	GDExtensionPtrBuiltInMethod pfa_resize = nullptr;
	GDExtensionPtrBuiltInMethod pf64_size = nullptr;
	GDExtensionPtrBuiltInMethod pf64_resize = nullptr;
	GDExtensionPtrBuiltInMethod pia_size = nullptr;
	GDExtensionPtrBuiltInMethod pia_resize = nullptr;
	GDExtensionPtrBuiltInMethod pba_size = nullptr;

	GDExtensionVariantFromTypeConstructorFunc to_var_bool = nullptr;
	GDExtensionVariantFromTypeConstructorFunc to_var_int = nullptr;
	GDExtensionVariantFromTypeConstructorFunc to_var_float = nullptr;
	GDExtensionVariantFromTypeConstructorFunc to_var_pfa = nullptr;
	GDExtensionVariantFromTypeConstructorFunc to_var_pf64 = nullptr;
	GDExtensionVariantFromTypeConstructorFunc to_var_pia = nullptr;

	GDExtensionTypeFromVariantConstructorFunc from_var_bool = nullptr;
	GDExtensionTypeFromVariantConstructorFunc from_var_int = nullptr;
	GDExtensionTypeFromVariantConstructorFunc from_var_float = nullptr;
	GDExtensionTypeFromVariantConstructorFunc from_var_arr = nullptr;
	GDExtensionTypeFromVariantConstructorFunc from_var_pfa = nullptr;
	GDExtensionTypeFromVariantConstructorFunc from_var_pf64 = nullptr;
	GDExtensionTypeFromVariantConstructorFunc from_var_pia = nullptr;
	GDExtensionTypeFromVariantConstructorFunc from_var_pba = nullptr;

	// Cached Godot engine MethodBinds (exact Godot 4.7.2 hashes)
	GDExtensionMethodBindPtr mb_is_phys_proc = nullptr;
	GDExtensionMethodBindPtr mb_set_notify_local = nullptr;
	GDExtensionMethodBindPtr mb_set_position = nullptr;
	GDExtensionMethodBindPtr mb_get_position = nullptr;
	GDExtensionMethodBindPtr mb_set_global_position = nullptr;
	GDExtensionMethodBindPtr mb_get_global_position = nullptr;
	GDExtensionMethodBindPtr mb_set_rotation = nullptr;
	GDExtensionMethodBindPtr mb_get_rotation = nullptr;
	GDExtensionMethodBindPtr mb_is_on_floor = nullptr;
};

Api g_api;
GDExtensionClassLibraryPtr g_library = nullptr;
GDStringName g_sn_class;
GDStringName g_sn_parent;

static GDStringName make_sn(const char *s) {
	GDStringName sn;
	g_api.sn_new_latin1(&sn, s, 0);
	return sn;
}

static GDString make_str(const char *s) {
	GDString st;
	g_api.str_new_latin1(&st, s);
	return st;
}

static int64_t builtin_size(GDExtensionPtrBuiltInMethod fn, void *obj) {
	int64_t ret = 0;
	fn(obj, nullptr, &ret, 0);
	return ret;
}

static void builtin_resize(GDExtensionPtrBuiltInMethod fn, void *obj, int64_t sz) {
	const void *args[1] = { &sz };
	int64_t ret = 0;
	fn(obj, args, &ret, 1);
}

static inline float clampf_c(float v, float lo, float hi) {
	return v < lo ? lo : (v > hi ? hi : v);
}

static inline float lerpf_c(float a, float b, float t) {
	return a + (b - a) * t;
}

// GDScript does trigonometry in float64 and narrows on store. The float32 libm calls
// round differently from one glibc version to the next, so they cannot match it.
static inline double yaw_towards(float x, float z) {
	return std::atan2(static_cast<double>(x), static_cast<double>(z));
}

static inline double angle_diff_c(double from, double to) {
	double d = std::fmod(to - from, TAU_D);
	return std::fmod(2.0 * d, TAU_D) - d;
}

static inline float fade_hit_light(float fl, float dur, float mix, float peak) {
	if (fl <= 0.0f) return 0.0f;
	if (peak == 0.0f) return fl * mix;
	float elapsed = (1.0f - fl) * dur;
	if (elapsed < peak) {
		return mix * lerpf_c(0.45f, 1.0f, elapsed / peak);
	}
	return mix * (fl * dur) / (dur - peak);
}

static inline int32_t floori_c(float v) {
	return static_cast<int32_t>(std::floor(v));
}

struct HordeStepperNative {
	// Dense SoA mob state owned in native C++ memory
	int32_t cap = 0;
	std::vector<uint64_t> node_id;
	std::vector<uint64_t> steer_mesh_id;
	std::vector<float> pos_x, pos_y, pos_z;
	std::vector<float> snap_x, snap_y, snap_z;
	std::vector<float> target_x, target_z, target_spd;
	std::vector<float> vel_x, vel_y, vel_z;
	std::vector<float> steer_x, steer_z;
	std::vector<float> sep_x, sep_z;
	std::vector<float> shoulder_x, shoulder_z;
	std::vector<float> sw_fwd, sw_side;
	std::vector<float> half_h, yaw;
	std::vector<float> flash, flash_dur, flash_mix, flash_peak;
	std::vector<double> radius, pending_acc, bait_acc, last_elapsed;
	std::vector<int32_t> flags, serial, rank, last_tick, manual_frame, shoulder_tick;
	std::vector<int32_t> proxy_slot, batch_id, spatial_cx, spatial_cz, swarm_id, wing_state;
	std::vector<uint8_t> tier, flash_dirty, clock_dirty;

	// Flat 256-bucket spatial hash
	int32_t cell_head[HASH_BUCKETS];
	std::vector<int32_t> cell_next, cell_cx, cell_cz;
	bool snap_valid = false;

	// Cached analytic terrain heightfield (exact match to terrain.gd:532-550)
	bool has_hf = false;
	float hf_half = 200.0f;
	float hf_inv_step = 0.5f;
	int32_t hf_cells = 200;
	int32_t hf_side = 201;
	float hf_max_cell = 199.999f;
	bool hf_has_holes = false;
	std::vector<float> hf_heights;
	std::vector<uint8_t> hf_holes;
	std::vector<float> hf_under;

	// Scratch buffers reused across ticks (zero per-tick heap allocations)
	std::vector<int32_t> events;
	std::vector<uint8_t> batch_dirty_local;

	void ensure_capacity(int32_t need) {
		if (cap >= need) return;
		int32_t ncap = cap > 64 ? cap : 64;
		while (ncap < need) ncap *= 2;
		cap = ncap;
		node_id.resize(ncap, 0);
		steer_mesh_id.resize(ncap, 0);
		pos_x.resize(ncap, 0.0f); pos_y.resize(ncap, 0.0f); pos_z.resize(ncap, 0.0f);
		snap_x.resize(ncap, 0.0f); snap_y.resize(ncap, 0.0f); snap_z.resize(ncap, 0.0f);
		target_x.resize(ncap, NAN); target_z.resize(ncap, NAN); target_spd.resize(ncap, 0.0f);
		vel_x.resize(ncap, 0.0f); vel_y.resize(ncap, 0.0f); vel_z.resize(ncap, 0.0f);
		steer_x.resize(ncap, 0.0f); steer_z.resize(ncap, 0.0f);
		sep_x.resize(ncap, 0.0f); sep_z.resize(ncap, 0.0f);
		shoulder_x.resize(ncap, 0.0f); shoulder_z.resize(ncap, 0.0f);
		sw_fwd.resize(ncap, 0.0f); sw_side.resize(ncap, 0.0f);
		half_h.resize(ncap, 0.5f); yaw.resize(ncap, INFINITY);
		flash.resize(ncap, 0.0f); flash_dur.resize(ncap, 0.1f);
		flash_mix.resize(ncap, 0.0f); flash_peak.resize(ncap, 0.0f);
		radius.resize(ncap, 0.5); pending_acc.resize(ncap, 0.0); bait_acc.resize(ncap, 0.0);
		last_elapsed.resize(ncap, 0.0);
		flags.resize(ncap, 0); serial.resize(ncap, 0); rank.resize(ncap, 0);
		last_tick.resize(ncap, -1); manual_frame.resize(ncap, -1);
		shoulder_tick.resize(ncap, -1); proxy_slot.resize(ncap, -1);
		batch_id.resize(ncap, -1); spatial_cx.resize(ncap, 0); spatial_cz.resize(ncap, 0);
		swarm_id.resize(ncap, -1); wing_state.resize(ncap, -1);
		tier.resize(ncap, 0); flash_dirty.resize(ncap, 0); clock_dirty.resize(ncap, 0);
		cell_next.resize(ncap, -1); cell_cx.resize(ncap, 0); cell_cz.resize(ncap, 0);
	}

	void set_heightfield(const GDPackedArray &h_arr, const GDPackedArray &holes_arr,
			const GDPackedArray &under_arr, float half, int32_t cells, int32_t side, float inv_step) {
		int64_t h_sz = builtin_size(g_api.pfa_size, const_cast<GDPackedArray *>(&h_arr));
		if (h_sz <= 0 || cells <= 0 || side <= 0) {
			has_hf = false;
			hf_heights.clear();
			hf_holes.clear();
			hf_under.clear();
			return;
		}
		hf_heights.resize(static_cast<size_t>(h_sz));
		const float *hp = g_api.pfa_index_const(&h_arr, 0);
		std::memcpy(hf_heights.data(), hp, static_cast<size_t>(h_sz) * sizeof(float));

		int64_t hole_sz = builtin_size(g_api.pba_size, const_cast<GDPackedArray *>(&holes_arr));
		hf_has_holes = false;
		if (hole_sz > 0) {
			hf_holes.resize(static_cast<size_t>(hole_sz));
			const uint8_t *bp = g_api.pba_index_const(&holes_arr, 0);
			std::memcpy(hf_holes.data(), bp, static_cast<size_t>(hole_sz));
			for (int64_t k = 0; k < hole_sz; ++k) {
				if (hf_holes[k] != 0) { hf_has_holes = true; break; }
			}
		} else {
			hf_holes.clear();
		}

		int64_t under_sz = builtin_size(g_api.pfa_size, const_cast<GDPackedArray *>(&under_arr));
		if (under_sz > 0) {
			hf_under.resize(static_cast<size_t>(under_sz));
			const float *up = g_api.pfa_index_const(&under_arr, 0);
			std::memcpy(hf_under.data(), up, static_cast<size_t>(under_sz) * sizeof(float));
		} else {
			hf_under.clear();
		}
		hf_half = half;
		hf_cells = cells;
		hf_side = side;
		hf_inv_step = inv_step;
		hf_max_cell = static_cast<float>(cells) - 0.001f;
		has_hf = true;
	}

	inline double sample_height(float x, float z) const {
		double half_d = static_cast<double>(hf_half);
		double inv_d = static_cast<double>(hf_inv_step);
		double max_c = static_cast<double>(hf_cells) - 0.001;
		double gx = (static_cast<double>(x) + half_d) * inv_d;
		if (gx < 0.0) gx = 0.0; else if (gx > max_c) gx = max_c;
		double gz = (static_cast<double>(z) + half_d) * inv_d;
		if (gz < 0.0) gz = 0.0; else if (gz > max_c) gz = max_c;
		int32_t gi = static_cast<int32_t>(gx);
		int32_t gj = static_cast<int32_t>(gz);
		double fx = gx - static_cast<double>(gi);
		double fz = gz - static_cast<double>(gj);
		double offset = 0.0;
		bool turned = false;
		if (hf_has_holes) {
			const int32_t cell = gj * hf_cells + gi;
			if (hf_holes[cell] == 1) return hf_under[cell];
			// Split from north-west to south-east (ground_squares.gd).
			turned = hf_holes[cell] == 4;
			if (hf_holes[cell] == 2) {
				// Lowered roof. At the seam the higher retained floor wins.
				offset = hf_under[cell];
				const int left = fx == 0.0 && gi > 0 ? gi - 1 : gi;
				const int top = fz == 0.0 && gj > 0 ? gj - 1 : gj;
				for (int j = top; j <= gj; ++j) {
					for (int i = left; i <= gi; ++i) {
						const int k = j * hf_cells + i;
						if (hf_holes[k] == 0 || hf_holes[k] == 4) offset = 0.0;
						if (hf_holes[k] == 2) offset = std::max(offset, double(hf_under[k]));
					}
				}
			}
		}
		int32_t base = gj * hf_side + gi;
		double a = static_cast<double>(hf_heights[base]);
		double b = static_cast<double>(hf_heights[base + 1]);
		double c = static_cast<double>(hf_heights[base + hf_side]);
		double d = static_cast<double>(hf_heights[base + hf_side + 1]);
		// The same lines as ground_squares.gd height().
		if (turned) {
			return (fx >= fz ? a + (b - a) * fx + (d - b) * fz : a + (d - c) * fx + (c - a) * fz) + offset;
		}
		if (fx + fz <= 1.0) {
			return a + (b - a) * fx + (c - a) * fz + offset;
		}
		return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz) + offset;
	}

	void sync_slot(int32_t i, uint64_t nid, uint64_t mid, uint8_t tr,
			const float *f21, const int32_t *i12, double rad) {
		ensure_capacity(i + 1);
		node_id[i] = nid;
		steer_mesh_id[i] = mid;
		tier[i] = tr;
		pos_x[i] = f21[0]; pos_y[i] = f21[1]; pos_z[i] = f21[2];
		vel_x[i] = f21[3]; vel_y[i] = f21[4]; vel_z[i] = f21[5];
		steer_x[i] = f21[6]; steer_z[i] = f21[7];
		sep_x[i] = f21[8]; sep_z[i] = f21[9];
		shoulder_x[i] = f21[10]; shoulder_z[i] = f21[11];
		half_h[i] = f21[12]; radius[i] = rad; yaw[i] = f21[14];
		flash[i] = f21[15]; flash_dur[i] = f21[16]; flash_mix[i] = f21[17]; flash_peak[i] = f21[18];
		sw_fwd[i] = f21[19]; sw_side[i] = f21[20];
		flags[i] = i12[0]; serial[i] = i12[1]; rank[i] = i12[2];
		last_tick[i] = i12[3]; manual_frame[i] = i12[4]; shoulder_tick[i] = i12[5];
		proxy_slot[i] = i12[6]; batch_id[i] = i12[7];
		spatial_cx[i] = i12[8]; spatial_cz[i] = i12[9];
		swarm_id[i] = i12[10]; wing_state[i] = i12[11];
		pending_acc[i] = 0.0;
		bait_acc[i] = 0.0;
		last_elapsed[i] = 0.0;
		flash_dirty[i] = 0;
		clock_dirty[i] = 0;
	}

	void move_slot(int32_t dst, int32_t src) {
		if (dst == src || dst < 0 || src < 0 || dst >= cap || src >= cap) return;
		node_id[dst] = node_id[src];
		steer_mesh_id[dst] = steer_mesh_id[src];
		pos_x[dst] = pos_x[src]; pos_y[dst] = pos_y[src]; pos_z[dst] = pos_z[src];
		target_x[dst] = target_x[src]; target_z[dst] = target_z[src]; target_spd[dst] = target_spd[src];
		vel_x[dst] = vel_x[src]; vel_y[dst] = vel_y[src]; vel_z[dst] = vel_z[src];
		steer_x[dst] = steer_x[src]; steer_z[dst] = steer_z[src];
		sep_x[dst] = sep_x[src]; sep_z[dst] = sep_z[src];
		shoulder_x[dst] = shoulder_x[src]; shoulder_z[dst] = shoulder_z[src];
		sw_fwd[dst] = sw_fwd[src]; sw_side[dst] = sw_side[src];
		half_h[dst] = half_h[src]; radius[dst] = radius[src]; yaw[dst] = yaw[src];
		flash[dst] = flash[src]; flash_dur[dst] = flash_dur[src];
		flash_mix[dst] = flash_mix[src]; flash_peak[dst] = flash_peak[src];
		pending_acc[dst] = pending_acc[src]; bait_acc[dst] = bait_acc[src];
		last_elapsed[dst] = last_elapsed[src];
		flags[dst] = flags[src]; serial[dst] = serial[src]; rank[dst] = rank[src];
		last_tick[dst] = last_tick[src]; manual_frame[dst] = manual_frame[src];
		shoulder_tick[dst] = shoulder_tick[src]; proxy_slot[dst] = proxy_slot[src];
		batch_id[dst] = batch_id[src]; spatial_cx[dst] = spatial_cx[src];
		spatial_cz[dst] = spatial_cz[src]; swarm_id[dst] = swarm_id[src];
		wing_state[dst] = wing_state[src]; tier[dst] = tier[src];
		flash_dirty[dst] = flash_dirty[src]; clock_dirty[dst] = clock_dirty[src];
	}

	void build_spatial_grid(int32_t n) {
		std::memset(cell_head, -1, sizeof(cell_head));
		for (int32_t i = 0; i < n; ++i) {
			int32_t f = flags[i];
			if ((f & FLAG_ALIVE) == 0 || (f & FLAG_FROZEN) != 0) {
				snap_x[i] = pos_x[i];
				snap_y[i] = pos_y[i];
				snap_z[i] = pos_z[i];
				continue;
			}
			if ((f & FLAG_BATCHED) == 0) {
				GDExtensionObjectPtr obj = g_api.object_from_id(node_id[i]);
				if (obj) {
					GDVector3 p{0, 0, 0};
					if ((f & FLAG_FLAT_PARENT) != 0) {
						g_api.ptrcall(g_api.mb_get_position, obj, nullptr, &p);
					} else {
						g_api.ptrcall(g_api.mb_get_global_position, obj, nullptr, &p);
					}
					pos_x[i] = p.x;
					pos_y[i] = p.y;
					pos_z[i] = p.z;
				}
			}
			snap_x[i] = pos_x[i];
			snap_y[i] = pos_y[i];
			snap_z[i] = pos_z[i];
			int32_t cx = floori_c(pos_x[i] * INV_CELL);
			int32_t cz = floori_c(pos_z[i] * INV_CELL);
			cell_cx[i] = cx;
			cell_cz[i] = cz;
			int32_t h = ((cx * 73856093) ^ (cz * 19349663)) & HASH_MASK;
			cell_next[i] = cell_head[h];
			cell_head[h] = i;
		}
		snap_valid = true;
	}

	inline void pack_approach(int32_t i, float dx, float dz, float speed, float &ox_out, float &oz_out) const {
		int32_t ser = serial[i];
		bool follows = (ser & 1) != 0;
		bool is_mid = tier[i] == TIER_MID;
		bool avoid = !is_mid;
		double spacing = CHASER_PROXY_SPACING;
		if ((!follows && !avoid) || (flags[i] & FLAG_FLANKER) != 0) {
			ox_out = dx;
			oz_out = dz;
			return;
		}
		double dx_d = static_cast<double>(dx);
		double dz_d = static_cast<double>(dz);
		double speed_d = static_cast<double>(speed);
		double ax = static_cast<double>(snap_x[i]);
		double ay = static_cast<double>(snap_y[i]);
		double az = static_cast<double>(snap_z[i]);
		double inv_spd = 1.0 / speed_d;
		double fwd_x = dx_d * inv_spd, fwd_z = dz_d * inv_spd;
		double side_x = -fwd_z, side_z = fwd_x;
		double search = CHASER_SHOULDER_SRCH > spacing ? CHASER_SHOULDER_SRCH : spacing;
		double spacing_sq = spacing * spacing;
		double best_score = INFINITY;
		int32_t lead_id = 0;
		double lead_gap = 0.0, lead_offset = 0.0;
		double spread_x = 0.0, spread_z = 0.0;

		int32_t min_cx = static_cast<int32_t>(std::floor((ax - search) * static_cast<double>(INV_CELL)));
		int32_t max_cx = static_cast<int32_t>(std::floor((ax + search) * static_cast<double>(INV_CELL)));
		int32_t min_cz = static_cast<int32_t>(std::floor((az - search) * static_cast<double>(INV_CELL)));
		int32_t max_cz = static_cast<int32_t>(std::floor((az + search) * static_cast<double>(INV_CELL)));
		for (int32_t cx = min_cx; cx <= max_cx; ++cx) {
			for (int32_t cz = min_cz; cz <= max_cz; ++cz) {
				int32_t h = ((cx * 73856093) ^ (cz * 19349663)) & HASH_MASK;
				for (int32_t j = cell_head[h]; j >= 0; j = cell_next[j]) {
					if (j == i || cell_cx[j] != cx || cell_cz[j] != cz) continue;
					int32_t fj = flags[j];
					if ((fj & FLAG_ALIVE) == 0 || std::fabs(static_cast<double>(snap_y[j]) - ay) > 2.0) continue;
					double ox = static_cast<double>(snap_x[j]) - ax;
					double oz = static_cast<double>(snap_z[j]) - az;
					bool is_runner = (fj & FLAG_CHASER) != 0;
					if (avoid && (!is_runner || (fj & FLAG_CHASER_LUNGE) == 0)) {
						double d2 = ox * ox + oz * oz;
						if (d2 < spacing_sq) {
							double d = std::sqrt(d2);
							double lateral = ox * side_x + oz * side_z;
							double fwd_dot = ox * fwd_x + oz * fwd_z;
							double away_x, away_z;
							if (std::fabs(fwd_dot) < 0.75) {
								double sgn;
								if (std::fabs(lateral) < 0.08) {
									int32_t diff = serial[j] - ser;
									sgn = diff > 0 ? 1.0 : (diff < 0 ? -1.0 : 0.0);
								} else {
									sgn = lateral > 0.0 ? -1.0 : (lateral < 0.0 ? 1.0 : 0.0);
								}
								away_x = side_x * sgn;
								away_z = side_z * sgn;
							} else {
								double inv_d = -1.0 / (d > 0.0001 ? d : 0.0001);
								away_x = ox * inv_d;
								away_z = oz * inv_d;
							}
							double w = (spacing - d) * 3.0;
							spread_x += away_x * w;
							spread_z += away_z * w;
						}
					}
					if (is_runner && follows && (fj & FLAG_CHASER_CHASE) != 0 &&
							(serial[j] & 1) == 0 && (fj & FLAG_CAN_RALLY) != 0 && (fj & FLAG_FLANKER) == 0) {
						double ahead = ox * fwd_x + oz * fwd_z;
						if (ahead >= -0.35 && ahead <= 4.8) {
							double across = ox * side_x + oz * side_z;
							double ex = ahead - CHASER_ROW_DEPTH;
							double ey = std::fabs(across) - CHASER_SHOULDER;
							double score = ex * ex + ey * ey;
							int32_t jser = serial[j];
							if (score < best_score || (score == best_score && jser < lead_id)) {
								best_score = score;
								lead_id = jser;
								lead_gap = ahead;
								lead_offset = across;
							}
						}
					}
				}
			}
		}

		double app_x = dx_d, app_z = dz_d;
		if (lead_id != 0) {
			double shoulder = (lead_offset > 0.0 || (lead_offset == 0.0 && (ser & 3) == 1))
					? CHASER_SHOULDER : -CHASER_SHOULDER;
			double advance = 1.0 + (lead_gap - CHASER_ROW_DEPTH) * 0.5;
			if (advance < 0.16) advance = 0.16;
			else if (advance > 1.0) advance = 1.0;
			double shift = (lead_offset - shoulder) * 2.8;
			app_x = dx_d * advance + side_x * shift;
			app_z = dz_d * advance + side_z * shift;
		}
		double sp_len2 = spread_x * spread_x + spread_z * spread_z;
		if (sp_len2 > 12.25) {
			double sp_s = 3.5 / std::sqrt(sp_len2);
			spread_x *= sp_s;
			spread_z *= sp_s;
		}
		double out_x = app_x + spread_x;
		double out_z = app_z + spread_z;
		double out_len2 = out_x * out_x + out_z * out_z;
		if (out_len2 > speed_d * speed_d) {
			double out_s = speed_d / std::sqrt(out_len2);
			out_x *= out_s;
			out_z *= out_s;
		}
		ox_out = static_cast<float>(out_x);
		oz_out = static_cast<float>(out_z);
	}

	inline void separation(int32_t i, double span, float side_x, float side_z,
			float &px_out, float &pz_out) const {
		float ax = snap_x[i], ay = snap_y[i], az = snap_z[i];
		int32_t ser_i = serial[i];
		int32_t min_cx = static_cast<int32_t>(std::floor((static_cast<double>(ax) - span) * static_cast<double>(INV_CELL)));
		int32_t max_cx = static_cast<int32_t>(std::floor((static_cast<double>(ax) + span) * static_cast<double>(INV_CELL)));
		int32_t min_cz = static_cast<int32_t>(std::floor((static_cast<double>(az) - span) * static_cast<double>(INV_CELL)));
		int32_t max_cz = static_cast<int32_t>(std::floor((static_cast<double>(az) + span) * static_cast<double>(INV_CELL)));
		double r_sq = span * span;
		float push_x = 0.0f, push_z = 0.0f;
		for (int32_t cx = min_cx; cx <= max_cx; ++cx) {
			for (int32_t cz = min_cz; cz <= max_cz; ++cz) {
				int32_t h = ((cx * 73856093) ^ (cz * 19349663)) & HASH_MASK;
				for (int32_t j = cell_head[h]; j >= 0; j = cell_next[j]) {
					if (j == i || cell_cx[j] != cx || cell_cz[j] != cz) continue;
					int32_t fj = flags[j];
					if ((fj & FLAG_ALIVE) == 0 || (fj & FLAG_FROZEN) != 0) continue;
					if (std::fabs(static_cast<double>(ay - snap_y[j])) > 2.0) continue;
					float rx = ax - snap_x[j];
					float rz = az - snap_z[j];
					float d2 = rx * rx + rz * rz;
					double len_sq = static_cast<double>(d2);
					if (len_sq < r_sq && std::fabs(static_cast<double>(rx * side_x + rz * side_z)) < 0.08) {
						int32_t diff = ser_i - serial[j];
						float bias = diff > 0 ? 1.0f : (diff < 0 ? -1.0f : 0.0f);
						float sc = static_cast<float>(span - std::sqrt(len_sq));
						push_x += ((side_x * bias) * sc) * 1.5f;
						push_z += ((side_z * bias) * sc) * 1.5f;
					}
					if (len_sq > 0.0001 && len_sq < r_sq) {
						double dist = std::sqrt(len_sq);
						float fdist = static_cast<float>(dist);
						float nx = rx / fdist;
						float nz = rz / fdist;
						if (std::fabs(static_cast<double>(rz * side_x - rx * side_z)) < 0.75) {
							float nds = nx * side_x + nz * side_z;
							nx = side_x * nds;
							nz = side_z * nds;
						}
						float sc = static_cast<float>(span - dist);
						push_x += (nx * sc) * 3.8f;
						push_z += (nz * sc) * 3.8f;
					}
				}
			}
		}
		px_out = push_x;
		pz_out = push_z;
	}

	inline void spaced_approach(int32_t i, float dx, float dz, int32_t tick,
			float &ox_out, float &oz_out) {
		if ((dx == 0.0f && dz == 0.0f) || (flags[i] & FLAG_CROWD_STEER) == 0 || (flags[i] & FLAG_HAS_MOVE_IDX) == 0) {
			ox_out = dx; oz_out = dz;
			return;
		}
		float speed = std::sqrt(dx * dx + dz * dz);
		float side_x = -dz / speed, side_z = dx / speed;
		int32_t st = shoulder_tick[i];
		int32_t ser = serial[i];
		if (st < 0 || tick - st >= 8 || ((tick + ser) & 7) == 0) {
			double span = radius[i] * 2.0 + 1.0;
			if (span < 2.1) span = 2.1;
			else if (span > 3.6) span = 3.6;
			float sx = 0.0f, sz = 0.0f;
			separation(i, span, side_x, side_z, sx, sz);
			shoulder_x[i] = sx;
			shoulder_z[i] = sz;
			shoulder_tick[i] = tick;
		}
		float px = shoulder_x[i], pz = shoulder_z[i];
		if (px == 0.0f && pz == 0.0f) {
			ox_out = dx; oz_out = dz;
			return;
		}
		float fwd_x = dx / speed, fwd_z = dz / speed;
		double spd_d = static_cast<double>(speed);
		double ac_d = static_cast<double>(px * side_x + pz * side_z);
		double ac_lim = spd_d * 0.64;
		if (ac_d < -ac_lim) ac_d = -ac_lim;
		else if (ac_d > ac_lim) ac_d = ac_lim;
		double yd_d = -static_cast<double>(px * fwd_x + pz * fwd_z);
		double yd_lim = spd_d * 0.9;
		if (yd_d < 0.0) yd_d = 0.0;
		else if (yd_d > yd_lim) yd_d = yd_lim;
		float across = static_cast<float>(ac_d);
		float yield_front = static_cast<float>(yd_d);
		float ox = (dx - fwd_x * yield_front) + side_x * across;
		float oz = (dz - fwd_z * yield_front) + side_z * across;
		float ol = std::sqrt(ox * ox + oz * oz);
		if (ol > 0.0f && speed < ol) {
			ox = (ox / ol) * speed;
			oz = (oz / ol) * speed;
		}
		ox_out = ox;
		oz_out = oz;
	}

	inline void write_node_pos(GDExtensionObjectPtr obj, bool flat_parent, float nx, float ny, float nz) const {
		GDExtensionBool b_false = 0;
		GDExtensionBool b_true = 1;
		const void *a_false[1] = { &b_false };
		const void *a_true[1] = { &b_true };
		GDVector3 pos{nx, ny, nz};
		const void *a_pos[1] = { &pos };
		g_api.ptrcall(g_api.mb_set_notify_local, obj, a_false, nullptr);
		if (flat_parent) {
			g_api.ptrcall(g_api.mb_set_position, obj, a_pos, nullptr);
		} else {
			g_api.ptrcall(g_api.mb_set_global_position, obj, a_pos, nullptr);
		}
		g_api.ptrcall(g_api.mb_set_notify_local, obj, a_true, nullptr);
	}

	void step_tick(int32_t n, double tick_dt, int32_t slot_tick, bool horde_on, bool flow_live,
			float bx, float bz, float ball_spd, float flash_scale,
			const GDPackedArray &sw_states_arr, const GDPackedArray &sw_highs_arr,
			const GDPackedArray &sw_data_arr,
			const GDPackedArray &b_strides_arr, GDArray &batch_bufs_arr) {
		events.clear();
		snap_valid = false;
		if (n <= 0 || !has_hf) return;
		ensure_capacity(n);

		int64_t n_sw = builtin_size(g_api.pia_size, const_cast<GDPackedArray *>(&sw_states_arr));
		const int32_t *sw_states = n_sw > 0 ? g_api.pia_index_const(&sw_states_arr, 0) : nullptr;
		int64_t n_swh = builtin_size(g_api.pba_size, const_cast<GDPackedArray *>(&sw_highs_arr));
		const uint8_t *sw_highs = n_swh > 0 ? g_api.pba_index_const(&sw_highs_arr, 0) : nullptr;
		int64_t n_swd = builtin_size(g_api.pfa_size, const_cast<GDPackedArray *>(&sw_data_arr));
		const float *sw_data = n_swd > 0 ? g_api.pfa_index_const(&sw_data_arr, 0) : nullptr;

		int64_t n_batches = builtin_size(g_api.pia_size, const_cast<GDPackedArray *>(&b_strides_arr));
		const int32_t *b_strides = n_batches > 0 ? g_api.pia_index_const(&b_strides_arr, 0) : nullptr;

		// Check if spatial grid is needed this tick (FAR walkers or scattered swarms)
		bool need_grid = false;
		if (horde_on) {
			for (int32_t i = 0; i < n; ++i) {
				int32_t f = flags[i];
				if ((f & FLAG_ALIVE) != 0 && (f & FLAG_FROZEN) == 0 && (tier[i] == TIER_FAR || (f & FLAG_SWARM) != 0)) {
					need_grid = true;
					break;
				}
			}
		}
		if (need_grid) {
			build_spatial_grid(n);
		}

		// Lazily checkout MultiMesh PackedFloat32Arrays from batch_bufs_arr on first write
		std::vector<GDPackedArray> local_bufs(static_cast<size_t>(n_batches));
		std::vector<float *> local_ptrs(static_cast<size_t>(n_batches), nullptr);
		std::vector<int64_t> local_lens(static_cast<size_t>(n_batches), 0);
		batch_dirty_local.assign(static_cast<size_t>(n_batches), 0);

		auto get_batch_ptr = [&](int32_t bid) -> float * {
			if (bid < 0 || bid >= n_batches) return nullptr;
			if (!local_ptrs[bid]) {
				GDExtensionVariantPtr vp = g_api.array_index(&batch_bufs_arr, bid);
				g_api.from_var_pfa(&local_bufs[bid], vp);
				int64_t len = builtin_size(g_api.pfa_size, &local_bufs[bid]);
				local_lens[bid] = len;
				if (len > 0) {
					local_ptrs[bid] = g_api.pfa_index(&local_bufs[bid], 0);
				}
			}
			batch_dirty_local[bid] = 1;
			return local_ptrs[bid];
		};

		auto push_evt = [&](int32_t idx, int32_t code) {
			events.push_back(idx);
			events.push_back(code);
		};

		for (int32_t i = 0; i < n; ++i) {
			int32_t f = flags[i];
			if ((f & FLAG_ALIVE) == 0 || (f & FLAG_FROZEN) != 0) continue;
			GDExtensionObjectPtr obj = g_api.object_from_id(node_id[i]);
			if (!obj) {
				flags[i] = 0;
				push_evt(i, EVT_NODE_DEAD);
				continue;
			}
			uint8_t tr = tier[i];

			// --- NEAR tier (already stepped by GDScript in SceneTree order before MID/FAR) ---
			if (tr == TIER_NEAR) {
				continue;
			}

			// --- MID & FAR tiers ---
			if ((f & FLAG_PRIORITY) != 0) continue;
			GDExtensionBool phys_on = 0;
			g_api.ptrcall(g_api.mb_is_phys_proc, obj, nullptr, &phys_on);
			if (phys_on) {
				push_evt(i, EVT_SYNC_RATE);
				continue;
			}
			if ((f & FLAG_BATCHED) == 0) continue;
			int32_t lt = last_tick[i];
			if (slot_tick == lt || slot_tick == manual_frame[i]) continue;
			bool is_far = (tr == TIER_FAR);
			bool due = is_far || (((slot_tick + 2) & 15) == (serial[i] & 15));
			if (lt < 0) due = true;

			bool is_hover_far = is_far && (f & FLAG_HOVER_FAR) != 0;
			if (((f & FLAG_CAN_FAST) != 0 || is_hover_far) && (is_far || !due)) {
				// Non-standard play check -> hand off to GDScript
				if ((f & FLAG_FLOW_LIVE) == 0) {
					push_evt(i, EVT_CUSTOM_TARGET);
					continue;
				}
				bool is_sw = (f & FLAG_SWARM) != 0;
				bool sw_recompute = false;
				int32_t sw_st = -1;
				int32_t sid = swarm_id[i];
				if (is_sw) {
					sw_st = (sid >= 0 && sid < n_sw) ? sw_states[sid] : -1;
					int32_t sw_stride = (rank[i] >= 8) ? 8 : 6;
					bool can_reuse = !flow_live || (horde_on && rank[i] >= 2 && sw_st >= 0 &&
							sw_st != SWARM_STATE_DIVING && wing_state[i] == sw_st &&
							((serial[i] + slot_tick) % sw_stride) != 0);
					if (!can_reuse) {
						// Only MID diving (needs _dive_check) or low-rank scattered (needs _spread/_lead_into_pin) need GDScript
						bool need_gd = (sid < 0 || sid * 6 + 5 >= n_swd || sw_st < 0) ||
							(!is_far && sw_st == SWARM_STATE_DIVING) ||
							(sw_st == SWARM_STATE_SCAT && !is_far && (!horde_on || rank[i] < 2));
						if (need_gd) {
							push_evt(i, EVT_SWARM_DUE);
							continue;
						}
						sw_recompute = true;
					}
				} else if (!is_far && (f & FLAG_CUSTOM_MID) != 0) {
					push_evt(i, EVT_MID_CUSTOM);
					continue;
				}

				int32_t ticks = lt >= 0 ? (slot_tick - lt) : 1;
				if (ticks < 1) ticks = 1;
				double max_el = is_far ? 0.70 : 0.30;
				double elapsed = static_cast<double>(ticks) * tick_dt;
				if (elapsed > max_el) elapsed = max_el;
				last_tick[i] = slot_tick;
				manual_frame[i] = slot_tick;
				double move_dt = elapsed;
				if (!is_far) {
					pending_acc[i] += elapsed;
					move_dt = tick_dt;
				}
				bait_acc[i] += elapsed;
				last_elapsed[i] = elapsed;
				clock_dirty[i] = 1;

				if ((f & FLAG_SOAKED) != 0) {
					push_evt(i, EVT_SOAKED);
				}

				int32_t bid = batch_id[i];
				int32_t pslot = proxy_slot[i];
				if (flash[i] > 0.0f) {
					float nfl = static_cast<float>(static_cast<double>(flash[i]) - elapsed / static_cast<double>(flash_dur[i]));
					if (nfl < 0.0f) nfl = 0.0f;
					flash[i] = nfl;
					flash_dirty[i] = 1;
					if (bid >= 0 && pslot >= 0 && bid < n_batches && b_strides[bid] >= 16) {
						float *ptr = get_batch_ptr(bid);
						int64_t o = static_cast<int64_t>(pslot) * b_strides[bid] + 12;
						if (ptr && o + 3 < local_lens[bid]) {
							float lift = fade_hit_light(nfl, flash_dur[i], flash_mix[i], flash_peak[i]) * flash_scale;
							ptr[o]     = 1.0f + lift * 2.0f;
							ptr[o + 1] = 1.0f + lift * 1.7f;
							ptr[o + 2] = 1.0f + lift;
							ptr[o + 3] = 1.0f;
						}
					} else {
						push_evt(i, EVT_FLASH_PAINT);
					}
				}

				float dx = 0.0f, dz = 0.0f;
				if (is_far && !is_sw) {
					if (flow_live) {
						float tbx = (f & FLAG_PLAYER_TARGET) != 0 ? bx : target_x[i];
						float tbz = (f & FLAG_PLAYER_TARGET) != 0 ? bz : target_z[i];
						if (!std::isnan(tbx)) {
						double rx = static_cast<double>(tbx) - static_cast<double>(pos_x[i]);
						double rz = static_cast<double>(tbz) - static_cast<double>(pos_z[i]);
						double d2 = rx * rx + rz * rz;
						if (d2 > 1.0) {
							double scale_d = static_cast<double>(FAR_SPEED) / std::sqrt(d2);
							dx = static_cast<float>(rx * scale_d);
							dz = static_cast<float>(rz * scale_d);
							if (horde_on) {
								if ((f & FLAG_CHASER) != 0) {
									if ((f & FLAG_FLANKER) == 0) {
										float stx = steer_x[i], stz = steer_z[i];
										if ((stx == 0.0f && stz == 0.0f) || (slot_tick % CHASER_FAR_TICKS) == (serial[i] % CHASER_FAR_TICKS)) {
											float ax = dx, az = dz;
											pack_approach(i, dx, dz, FAR_SPEED, ax, az);
											steer_x[i] = ax; steer_z[i] = az;
											dx = ax; dz = az;
										} else {
											dx = stx; dz = stz;
										}
									}
								} else {
									float ax = dx, az = dz;
									spaced_approach(i, dx, dz, slot_tick, ax, az);
									dx = ax; dz = az;
								}
							}
						}
						}
					}
					if ((f & FLAG_STEERS_MESH) != 0 && (dx != 0.0f || dz != 0.0f)) {
						float cur_yaw = yaw[i];
						if (std::isinf(cur_yaw) || (((slot_tick + serial[i]) & 3) == 0)) {
							if ((f & FLAG_FLAT_PARENT) != 0 && steer_mesh_id[i] != 0) {
								GDExtensionObjectPtr mesh = g_api.object_from_id(steer_mesh_id[i]);
								if (mesh) {
									double next_yaw = yaw_towards(-dx, -dz);
									GDVector3 rot{0, 0, 0};
									if (std::isinf(cur_yaw)) {
										g_api.ptrcall(g_api.mb_get_rotation, mesh, nullptr, &rot);
										cur_yaw = rot.y;
									}
									if (std::fabs(angle_diff_c(cur_yaw, next_yaw)) > 0.025) {
										yaw[i] = static_cast<float>(next_yaw);
										rot.y = yaw[i];
										const void *a_rot[1] = { &rot };
										g_api.ptrcall(g_api.mb_set_rotation, mesh, a_rot, nullptr);
										if (bid >= 0 && pslot >= 0 && bid < n_batches) {
											float *ptr = get_batch_ptr(bid);
											int64_t o = static_cast<int64_t>(pslot) * b_strides[bid];
											if (ptr && o + 11 < local_lens[bid]) {
												float cy = static_cast<float>(std::cos(next_yaw));
												float sy = static_cast<float>(std::sin(next_yaw));
												ptr[o]     = cy;  ptr[o + 1] = 0.0f; ptr[o + 2]  = sy;
												ptr[o + 4] = 0.0f; ptr[o + 5] = 1.0f; ptr[o + 6]  = 0.0f;
												ptr[o + 8] = -sy; ptr[o + 9] = 0.0f; ptr[o + 10] = cy;
											}
										}
									} else {
										yaw[i] = cur_yaw;
									}
								}
							} else {
								push_evt(i, EVT_YAW_CUSTOM);
							}
						}
					}
				} else if (is_sw) {
					if (flow_live) {
						if (sw_recompute) {
							wing_state[i] = sw_st;
							if (sw_st == SWARM_STATE_SCAT) {
								float tbx = (f & FLAG_PLAYER_TARGET) != 0 ? bx : target_x[i];
								float tbz = (f & FLAG_PLAYER_TARGET) != 0 ? bz : target_z[i];
								float tspd = (f & FLAG_PLAYER_TARGET) != 0 ? ball_spd : target_spd[i];
								if (!std::isnan(tbx)) {
								float rx = tbx - pos_x[i];
								float rz = tbz - pos_z[i];
								float d2 = rx * rx + rz * rz;
								if (d2 > static_cast<float>(SWARM_FOLLOW_GAP * SWARM_FOLLOW_GAP)) {
									float d = std::sqrt(d2);
									double spd_d = static_cast<double>(tspd) + (static_cast<double>(d) - SWARM_FOLLOW_GAP) * SWARM_FOLLOW_CLOSE;
									if (spd_d > static_cast<double>(SWARM_MAX_SPEED)) spd_d = static_cast<double>(SWARM_MAX_SPEED);
									float spd = static_cast<float>(spd_d);
									dx = (rx / d) * spd;
									dz = (rz / d) * spd;
									if (horde_on && spd > 0.0001f) {
										float ax = dx, az = dz;
										spaced_approach(i, dx, dz, slot_tick, ax, az);
										dx = ax; dz = az;
									}
								}
								}
							} else {
								bool recov = (sid >= 0 && sid < n_swh && (sw_highs[sid] & 2) != 0);
								if (!recov) {
									const float *sd = sw_data + sid * 6;
									float sx = sd[0] + sd[2] * sw_fwd[i] + sd[4] * sw_side[i];
									float sz = sd[1] + sd[3] * sw_fwd[i] + sd[5] * sw_side[i];
									float tx = (sx - pos_x[i]) * SWARM_SLOT_GAIN;
									float tz = (sz - pos_z[i]) * SWARM_SLOT_GAIN;
									float tl2 = tx * tx + tz * tz;
									if (tl2 > SWARM_MAX_SPEED * SWARM_MAX_SPEED) {
										float tl = std::sqrt(tl2);
										tx = (tx / tl) * SWARM_MAX_SPEED;
										tz = (tz / tl) * SWARM_MAX_SPEED;
									}
									dx = tx; dz = tz;
								}
							}
							steer_x[i] = dx;
							steer_z[i] = dz;
						} else {
							dx = steer_x[i];
							dz = steer_z[i];
						}
					}
				} else {
					// MID non-due standard walker (_continue_stride returns _lod_steer)
					if (flow_live) {
						dx = steer_x[i];
						dz = steer_z[i];
					} else {
						steer_x[i] = 0.0f;
						steer_z[i] = 0.0f;
					}
				}

				if (!is_sw) {
					if ((f & FLAG_CROWD_STEER) != 0) {
						dx = static_cast<float>(static_cast<double>(dx) + static_cast<double>(sep_x[i]));
						dz = static_cast<float>(static_cast<double>(dz) + static_cast<double>(sep_z[i]));
					} else {
						dx = 0.0f;
						dz = 0.0f;
					}
				}

				vel_x[i] = dx;
				vel_z[i] = dz;
				float nx = static_cast<float>(static_cast<double>(pos_x[i]) + static_cast<double>(dx) * move_dt);
				float nz = static_cast<float>(static_cast<double>(pos_z[i]) + static_cast<double>(dz) * move_dt);
				double py_d = static_cast<double>(pos_y[i]);
				double vy_d = static_cast<double>(vel_y[i]);
				double gy = sample_height(nx, nz);

				if (is_sw) {
					double hover = (sid >= 0 && sid < n_swh && (sw_highs[sid] & 1) != 0) ? SWARM_HOVER_HIGH : SWARM_HOVER;
					double t = SWARM_CLIMB * move_dt;
					if (t > 1.0) t = 1.0;
					double target_y = py_d + (gy + hover - py_d) * t;
					double min_y = gy + SWARM_HOVER;
					double next_y = target_y > min_y ? target_y : min_y;
					double denom = move_dt > 0.000001 ? move_dt : 0.000001;
					float vy_f = static_cast<float>((next_y - py_d) / denom);
					vy_d = static_cast<double>(vy_f);
					py_d = py_d + vy_d * move_dt;
				} else if (is_hover_far) {
					double gy0 = sample_height(pos_x[i], pos_z[i]);
					double diff = gy0 + static_cast<double>(WINCH_HOVER) - py_d;
					vy_d = diff * static_cast<double>(WINCH_CLIMB);
					py_d = py_d + vy_d * (1.0 - std::exp(-static_cast<double>(WINCH_CLIMB) * move_dt)) / static_cast<double>(WINCH_CLIMB);
				} else {
					double floor_y = gy + static_cast<double>(half_h[i]);
					if (vy_d > 0.0 || py_d > floor_y + 0.05) {
						vy_d -= static_cast<double>(GRAVITY) * move_dt;
						py_d += vy_d * move_dt;
						if (py_d <= floor_y) {
							py_d = floor_y;
							vy_d = 0.0;
						}
					} else {
						py_d = floor_y;
						vy_d = 0.0;
					}
				}
				float py = static_cast<float>(py_d);
				float vy = static_cast<float>(vy_d);

				pos_x[i] = nx; pos_y[i] = py; pos_z[i] = nz;
				vel_y[i] = vy;
				write_node_pos(obj, (f & FLAG_FLAT_PARENT) != 0, nx, py, nz);

				if (is_sw && (f & FLAG_PROXIED) == 0 && (dx * dx + dz * dz) > 0.25f) {
					GDVector3 rot{0.0f, static_cast<float>(yaw_towards(dx, dz)), 0.0f};
					const void *a_rot[1] = { &rot };
					g_api.ptrcall(g_api.mb_set_rotation, obj, a_rot, nullptr);
				}

				if ((f & FLAG_HAS_MOVE_IDX) != 0) {
					int32_t ncx = floori_c(nx * INV_CELL);
					int32_t ncz = floori_c(nz * INV_CELL);
					if (ncx != spatial_cx[i] || ncz != spatial_cz[i]) {
						spatial_cx[i] = ncx;
						spatial_cz[i] = ncz;
						push_evt(i, EVT_RELOCATE);
					}
				}

				if (bid >= 0 && pslot >= 0 && bid < n_batches) {
					if ((f & FLAG_FLAT_PARENT) != 0 && ((f & FLAG_CUSTOM_PROXY_XF) == 0 || (f & FLAG_STEERS_MESH) != 0)) {
						float *ptr = get_batch_ptr(bid);
						int64_t o = static_cast<int64_t>(pslot) * b_strides[bid];
						if (ptr && o + 11 < local_lens[bid]) {
							ptr[o + 3]  = nx;
							ptr[o + 7]  = py;
							ptr[o + 11] = nz;
						}
					} else {
						push_evt(i, EVT_MM_CUSTOM);
					}
				}
				continue;
			}

			push_evt(i, EVT_LOD_DUE);
		}

		// Commit modified PackedFloat32Arrays back into batch_bufs_arr
		for (int64_t bid = 0; bid < n_batches; ++bid) {
			if (batch_dirty_local[bid]) {
				GDExtensionVariantPtr vp = g_api.array_index(&batch_bufs_arr, bid);
				g_api.variant_destroy(vp);
				g_api.to_var_pfa(vp, &local_bufs[bid]);
				g_api.dtor_pfa(&local_bufs[bid]);
				push_evt(static_cast<int32_t>(bid), EVT_BATCH_DIRTY);
			}
		}
	}
};

// --- GDExtension class callbacks ---

static GDExtensionObjectPtr horde_create(void * /*userdata*/, GDExtensionBool /*notify_postinit*/) {
	GDExtensionObjectPtr obj = g_api.construct_obj3(&g_sn_parent);
	auto *self = new HordeStepperNative();
	g_api.object_set_instance(obj, &g_sn_class, self);
	static const GDExtensionInstanceBindingCallbacks kCallbacks = { nullptr, nullptr, nullptr };
	g_api.object_set_binding(obj, g_library, self, &kCallbacks);
	return obj;
}

static void horde_free(void * /*userdata*/, GDExtensionClassInstancePtr p_instance) {
	delete reinterpret_cast<HordeStepperNative *>(p_instance);
}

// Method 1: set_heightfield(heights, holes, under, half, cells, side, inv_step)
static void call_set_heightfield(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr /*r_ret*/, GDExtensionCallError *r_err) {
	if (argc != 7) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	GDPackedArray h, holes, under;
	double half = 0.0, inv_step = 0.5;
	int64_t cells = 0, side = 0;
	g_api.from_var_pfa(&h, const_cast<GDExtensionVariantPtr>(p_args[0]));
	g_api.from_var_pba(&holes, const_cast<GDExtensionVariantPtr>(p_args[1]));
	g_api.from_var_pfa(&under, const_cast<GDExtensionVariantPtr>(p_args[2]));
	g_api.from_var_float(&half, const_cast<GDExtensionVariantPtr>(p_args[3]));
	g_api.from_var_int(&cells, const_cast<GDExtensionVariantPtr>(p_args[4]));
	g_api.from_var_int(&side, const_cast<GDExtensionVariantPtr>(p_args[5]));
	g_api.from_var_float(&inv_step, const_cast<GDExtensionVariantPtr>(p_args[6]));
	self->set_heightfield(h, holes, under, static_cast<float>(half),
		static_cast<int32_t>(cells), static_cast<int32_t>(side), static_cast<float>(inv_step));
	g_api.dtor_pfa(&h);
	g_api.dtor_pba(&holes);
	g_api.dtor_pfa(&under);
	r_err->error = GDEXTENSION_CALL_OK;
}

// height_at(x, z): the ground as the steps see it. A library without it does not know the turned squares yet, and
// horde_soa.gd does not use it.
static void call_height_at(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
	if (argc != 2) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	double x = 0.0, z = 0.0;
	g_api.from_var_float(&x, const_cast<GDExtensionVariantPtr>(p_args[0]));
	g_api.from_var_float(&z, const_cast<GDExtensionVariantPtr>(p_args[1]));
	double height = self->has_hf ? self->sample_height(static_cast<float>(x), static_cast<float>(z)) : 0.0;
	g_api.to_var_float(r_ret, &height);
	r_err->error = GDEXTENSION_CALL_OK;
}

// Method 2: sync_slot(idx, node_id, mesh_id, tier, f21, i12, radius_d)
static void call_sync_slot(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr /*r_ret*/, GDExtensionCallError *r_err) {
	if (argc != 7) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t idx = 0, nid = 0, mid = 0, tr = 0;
	double rad = 0.5;
	GDPackedArray f19, i12;
	g_api.from_var_int(&idx, const_cast<GDExtensionVariantPtr>(p_args[0]));
	g_api.from_var_int(&nid, const_cast<GDExtensionVariantPtr>(p_args[1]));
	g_api.from_var_int(&mid, const_cast<GDExtensionVariantPtr>(p_args[2]));
	g_api.from_var_int(&tr, const_cast<GDExtensionVariantPtr>(p_args[3]));
	g_api.from_var_pfa(&f19, const_cast<GDExtensionVariantPtr>(p_args[4]));
	g_api.from_var_pia(&i12, const_cast<GDExtensionVariantPtr>(p_args[5]));
	g_api.from_var_float(&rad, const_cast<GDExtensionVariantPtr>(p_args[6]));
	if (idx >= 0 && builtin_size(g_api.pfa_size, &f19) >= 21 && builtin_size(g_api.pia_size, &i12) >= 12) {
		self->sync_slot(static_cast<int32_t>(idx), static_cast<uint64_t>(nid),
			static_cast<uint64_t>(mid), static_cast<uint8_t>(tr),
			g_api.pfa_index_const(&f19, 0), g_api.pia_index_const(&i12, 0), rad);
	}
	g_api.dtor_pfa(&f19);
	g_api.dtor_pia(&i12);
	r_err->error = GDEXTENSION_CALL_OK;
}

// Method 3: set_slot_rank(idx, rank)
static void call_move_slot(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr /*r_ret*/, GDExtensionCallError *r_err) {
	if (argc != 2) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t dst = 0, src = 0;
	g_api.from_var_int(&dst, const_cast<GDExtensionVariantPtr>(p_args[0]));
	g_api.from_var_int(&src, const_cast<GDExtensionVariantPtr>(p_args[1]));
	self->move_slot(static_cast<int32_t>(dst), static_cast<int32_t>(src));
	r_err->error = GDEXTENSION_CALL_OK;
}

static void call_set_slot_rank(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr /*r_ret*/, GDExtensionCallError *r_err) {
	if (argc != 2) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t idx = 0, rk = 0;
	g_api.from_var_int(&idx, const_cast<GDExtensionVariantPtr>(p_args[0]));
	g_api.from_var_int(&rk, const_cast<GDExtensionVariantPtr>(p_args[1]));
	if (idx >= 0 && idx < self->cap) {
		self->rank[idx] = static_cast<int32_t>(rk);
	}
	r_err->error = GDEXTENSION_CALL_OK;
}

// Method 4: set_slot_sep(idx, sx, sz)
static void call_set_slot_sep(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr /*r_ret*/, GDExtensionCallError *r_err) {
	if (argc != 3) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t idx = 0;
	double sx = 0.0, sz = 0.0;
	g_api.from_var_int(&idx, const_cast<GDExtensionVariantPtr>(p_args[0]));
	g_api.from_var_float(&sx, const_cast<GDExtensionVariantPtr>(p_args[1]));
	g_api.from_var_float(&sz, const_cast<GDExtensionVariantPtr>(p_args[2]));
	if (idx >= 0 && idx < self->cap) {
		self->sep_x[idx] = static_cast<float>(sx);
		self->sep_z[idx] = static_cast<float>(sz);
	}
	r_err->error = GDEXTENSION_CALL_OK;
}

// Method 4b: set_slot_shoulder(idx, shx, shz, sh_tick)
static void call_set_slot_shoulder(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr /*r_ret*/, GDExtensionCallError *r_err) {
	if (argc != 4) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t idx = 0, sh_t = -1;
	double shx = 0.0, shz = 0.0;
	g_api.from_var_int(&idx, const_cast<GDExtensionVariantPtr>(p_args[0]));
	g_api.from_var_float(&shx, const_cast<GDExtensionVariantPtr>(p_args[1]));
	g_api.from_var_float(&shz, const_cast<GDExtensionVariantPtr>(p_args[2]));
	g_api.from_var_int(&sh_t, const_cast<GDExtensionVariantPtr>(p_args[3]));
	if (idx >= 0 && idx < self->cap) {
		self->shoulder_x[idx] = static_cast<float>(shx);
		self->shoulder_z[idx] = static_cast<float>(shz);
		self->shoulder_tick[idx] = static_cast<int32_t>(sh_t);
	}
	r_err->error = GDEXTENSION_CALL_OK;
}

// Method 4c: set_slot_target(idx, tx, tz, tspd)
static void call_set_slot_target(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr /*r_ret*/, GDExtensionCallError *r_err) {
	if (argc != 4) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t idx = 0;
	double tx = 0.0, tz = 0.0, tspd = 0.0;
	g_api.from_var_int(&idx, const_cast<GDExtensionVariantPtr>(p_args[0]));
	g_api.from_var_float(&tx, const_cast<GDExtensionVariantPtr>(p_args[1]));
	g_api.from_var_float(&tz, const_cast<GDExtensionVariantPtr>(p_args[2]));
	g_api.from_var_float(&tspd, const_cast<GDExtensionVariantPtr>(p_args[3]));
	if (idx >= 0 && idx < self->cap) {
		self->target_x[idx] = static_cast<float>(tx);
		self->target_z[idx] = static_cast<float>(tz);
		self->target_spd[idx] = static_cast<float>(tspd);
	}
	r_err->error = GDEXTENSION_CALL_OK;
}

// Method 4d: set_slot_flags(idx, flags)
static void call_set_slot_flags(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr /*r_ret*/, GDExtensionCallError *r_err) {
	if (argc != 2) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t idx = 0, fl = 0;
	g_api.from_var_int(&idx, const_cast<GDExtensionVariantPtr>(p_args[0]));
	g_api.from_var_int(&fl, const_cast<GDExtensionVariantPtr>(p_args[1]));
	if (idx >= 0 && idx < self->cap) {
		self->flags[idx] = static_cast<int32_t>(fl);
	}
	r_err->error = GDEXTENSION_CALL_OK;
}

// Method 5: read_slot_flush(idx) -> PackedFloat64Array (19 doubles, empty if clean)
static void call_read_slot_flush(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
	if (argc != 1) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t idx = 0;
	g_api.from_var_int(&idx, const_cast<GDExtensionVariantPtr>(p_args[0]));
	GDPackedArray out;
	g_api.ctor_pf64_default(&out, nullptr);
	if (idx >= 0 && idx < self->cap && (self->clock_dirty[idx] || self->flash_dirty[idx])) {
		builtin_resize(g_api.pf64_resize, &out, 19);
		double *p = g_api.pf64_index(&out, 0);
		p[0]  = static_cast<double>(self->last_tick[idx]);
		p[1]  = self->pending_acc[idx];
		p[2]  = self->bait_acc[idx];
		p[3]  = static_cast<double>(self->flash[idx]);
		p[4]  = static_cast<double>(self->flash_dirty[idx]);
		p[5]  = static_cast<double>(self->vel_x[idx]);
		p[6]  = static_cast<double>(self->vel_y[idx]);
		p[7]  = static_cast<double>(self->vel_z[idx]);
		p[8]  = static_cast<double>(self->steer_x[idx]);
		p[9]  = static_cast<double>(self->steer_z[idx]);
		p[10] = static_cast<double>(self->shoulder_x[idx]);
		p[11] = static_cast<double>(self->shoulder_z[idx]);
		p[12] = static_cast<double>(self->shoulder_tick[idx]);
		p[13] = static_cast<double>(self->pos_x[idx]);
		p[14] = static_cast<double>(self->pos_y[idx]);
		p[15] = static_cast<double>(self->pos_z[idx]);
		p[16] = self->last_elapsed[idx];
		p[17] = static_cast<double>(self->wing_state[idx]);
		p[18] = static_cast<double>(self->yaw[idx]);
		self->pending_acc[idx] = 0.0;
		self->bait_acc[idx] = 0.0;
		self->clock_dirty[idx] = 0;
		self->flash_dirty[idx] = 0;
	}
	g_api.to_var_pf64(r_ret, &out);
	g_api.dtor_pf64(&out);
	r_err->error = GDEXTENSION_CALL_OK;
}

// Method 6: read_slot_state(idx) -> PackedFloat64Array (11 doubles: pos, vel, steer, last_elapsed, flash, last_tick)
static void call_read_slot_state(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
	if (argc != 1) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t idx = 0;
	g_api.from_var_int(&idx, const_cast<GDExtensionVariantPtr>(p_args[0]));
	GDPackedArray out;
	g_api.ctor_pf64_default(&out, nullptr);
	if (idx >= 0 && idx < self->cap) {
		builtin_resize(g_api.pf64_resize, &out, 11);
		double *p = g_api.pf64_index(&out, 0);
		p[0] = static_cast<double>(self->pos_x[idx]);
		p[1] = static_cast<double>(self->pos_y[idx]);
		p[2] = static_cast<double>(self->pos_z[idx]);
		p[3] = static_cast<double>(self->vel_x[idx]);
		p[4] = static_cast<double>(self->vel_y[idx]);
		p[5] = static_cast<double>(self->vel_z[idx]);
		p[6] = static_cast<double>(self->steer_x[idx]);
		p[7] = static_cast<double>(self->steer_z[idx]);
		p[8] = self->last_elapsed[idx];
		p[9] = static_cast<double>(self->flash[idx]);
		p[10] = static_cast<double>(self->last_tick[idx]);
	}
	g_api.to_var_pf64(r_ret, &out);
	g_api.dtor_pf64(&out);
	r_err->error = GDEXTENSION_CALL_OK;
}

// Method 7: read_positions(count) -> PackedFloat32Array (3 * count: x,y,z)
static void call_read_positions(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
	if (argc != 1) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t count = 0;
	g_api.from_var_int(&count, const_cast<GDExtensionVariantPtr>(p_args[0]));
	if (count > self->cap) count = self->cap;
	if (count < 0) count = 0;
	GDPackedArray out;
	g_api.ctor_pfa_default(&out, nullptr);
	if (count > 0) {
		builtin_resize(g_api.pfa_resize, &out, count * 3);
		float *p = g_api.pfa_index(&out, 0);
		for (int64_t i = 0; i < count; ++i) {
			p[i * 3]     = self->pos_x[i];
			p[i * 3 + 1] = self->pos_y[i];
			p[i * 3 + 2] = self->pos_z[i];
		}
	}
	g_api.to_var_pfa(r_ret, &out);
	g_api.dtor_pfa(&out);
	r_err->error = GDEXTENSION_CALL_OK;
}

// Method 7b: read_snap_positions(count) -> PackedFloat32Array (3 * count: pre-step snap x,y,z)
static void call_read_snap_positions(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
	if (argc != 1) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t count = 0;
	g_api.from_var_int(&count, const_cast<GDExtensionVariantPtr>(p_args[0]));
	if (count > self->cap) count = self->cap;
	if (count < 0) count = 0;
	GDPackedArray out;
	g_api.ctor_pfa_default(&out, nullptr);
	if (count > 0) {
		builtin_resize(g_api.pfa_resize, &out, count * 3);
		float *p = g_api.pfa_index(&out, 0);
		const auto &sx = self->snap_valid ? self->snap_x : self->pos_x;
		const auto &sy = self->snap_valid ? self->snap_y : self->pos_y;
		const auto &sz = self->snap_valid ? self->snap_z : self->pos_z;
		for (int64_t i = 0; i < count; ++i) {
			p[i * 3]     = sx[i];
			p[i * 3 + 1] = sy[i];
			p[i * 3 + 2] = sz[i];
		}
	}
	g_api.to_var_pfa(r_ret, &out);
	g_api.dtor_pfa(&out);
	r_err->error = GDEXTENSION_CALL_OK;
}

// Method 8: step_tick(count, tick_dt, slot_tick, horde_on, flow_live, bx, bz, ball_spd, flash_scale,
//                     swarm_states, swarm_highs, swarm_data, batch_strides, batch_bufs) -> PackedInt32Array
static void call_step_tick(void *, GDExtensionClassInstancePtr p_inst,
		const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc,
		GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
	if (argc != 14) { r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; return; }
	auto *self = reinterpret_cast<HordeStepperNative *>(p_inst);
	int64_t count = 0, slot_tick = 0;
	double tick_dt = 0.0, bx = 0.0, bz = 0.0, ball_spd = 0.0, flash_scale = 1.0;
	GDExtensionBool horde_on = 0, flow_live = 0;
	GDPackedArray sw_states, sw_highs, sw_data, b_strides;
	GDArray batch_bufs;

	g_api.from_var_int(&count, const_cast<GDExtensionVariantPtr>(p_args[0]));
	g_api.from_var_float(&tick_dt, const_cast<GDExtensionVariantPtr>(p_args[1]));
	g_api.from_var_int(&slot_tick, const_cast<GDExtensionVariantPtr>(p_args[2]));
	g_api.from_var_bool(&horde_on, const_cast<GDExtensionVariantPtr>(p_args[3]));
	g_api.from_var_bool(&flow_live, const_cast<GDExtensionVariantPtr>(p_args[4]));
	g_api.from_var_float(&bx, const_cast<GDExtensionVariantPtr>(p_args[5]));
	g_api.from_var_float(&bz, const_cast<GDExtensionVariantPtr>(p_args[6]));
	g_api.from_var_float(&ball_spd, const_cast<GDExtensionVariantPtr>(p_args[7]));
	g_api.from_var_float(&flash_scale, const_cast<GDExtensionVariantPtr>(p_args[8]));
	g_api.from_var_pia(&sw_states, const_cast<GDExtensionVariantPtr>(p_args[9]));
	g_api.from_var_pba(&sw_highs, const_cast<GDExtensionVariantPtr>(p_args[10]));
	g_api.from_var_pfa(&sw_data, const_cast<GDExtensionVariantPtr>(p_args[11]));
	g_api.from_var_pia(&b_strides, const_cast<GDExtensionVariantPtr>(p_args[12]));
	g_api.from_var_arr(&batch_bufs, const_cast<GDExtensionVariantPtr>(p_args[13]));

	self->step_tick(static_cast<int32_t>(count), tick_dt,
		static_cast<int32_t>(slot_tick), horde_on != 0, flow_live != 0,
		static_cast<float>(bx), static_cast<float>(bz), static_cast<float>(ball_spd), static_cast<float>(flash_scale),
		sw_states, sw_highs, sw_data, b_strides, batch_bufs);

	g_api.dtor_pia(&sw_states);
	g_api.dtor_pba(&sw_highs);
	g_api.dtor_pfa(&sw_data);
	g_api.dtor_pia(&b_strides);
	g_api.dtor_arr(&batch_bufs);

	GDPackedArray out;
	g_api.ctor_pia_default(&out, nullptr);
	if (!self->events.empty()) {
		builtin_resize(g_api.pia_resize, &out, static_cast<int64_t>(self->events.size()));
		int32_t *p = g_api.pia_index(&out, 0);
		std::memcpy(p, self->events.data(), self->events.size() * sizeof(int32_t));
	}
	g_api.to_var_pia(r_ret, &out);
	g_api.dtor_pia(&out);
	r_err->error = GDEXTENSION_CALL_OK;
}

static void reg_method(const GDStringName *of_class, const char *name, GDExtensionClassMethodCall fn,
		const std::vector<GDExtensionVariantType> &arg_types,
		GDExtensionVariantType ret_type) {
	GDStringName sn_name = make_sn(name);
	GDStringName sn_empty = make_sn("");
	GDString str_empty = make_str("");

	std::vector<GDExtensionPropertyInfo> args_info(arg_types.size());
	std::vector<GDExtensionClassMethodArgumentMetadata> args_meta(arg_types.size(), GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE);
	std::vector<GDStringName> arg_names(arg_types.size());
	for (size_t k = 0; k < arg_types.size(); ++k) {
		char buf[16];
		buf[0] = 'a'; buf[1] = static_cast<char>('0' + (k / 10)); buf[2] = static_cast<char>('0' + (k % 10)); buf[3] = '\0';
		arg_names[k] = make_sn(buf);
		args_info[k] = { arg_types[k], &arg_names[k], &sn_empty, 0, &str_empty, 0 };
	}

	GDExtensionPropertyInfo ret_info = { ret_type, &sn_empty, &sn_empty, 0, &str_empty, 0 };
	GDExtensionClassMethodInfo mi = {};
	mi.name = &sn_name;
	mi.method_userdata = nullptr;
	mi.call_func = fn;
	mi.ptrcall_func = nullptr;
	mi.method_flags = GDEXTENSION_METHOD_FLAGS_DEFAULT;
	mi.has_return_value = (ret_type != GDEXTENSION_VARIANT_TYPE_NIL) ? 1 : 0;
	mi.return_value_info = &ret_info;
	mi.return_value_metadata = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
	mi.argument_count = static_cast<uint32_t>(arg_types.size());
	mi.arguments_info = args_info.empty() ? nullptr : args_info.data();
	mi.arguments_metadata = args_meta.empty() ? nullptr : args_meta.data();
	mi.default_argument_count = 0;
	mi.default_arguments = nullptr;

	g_api.register_method(g_library, of_class, &mi);

	for (auto &an : arg_names) g_api.dtor_sn(&an);
	g_api.dtor_str(&str_empty);
	g_api.dtor_sn(&sn_empty);
	g_api.dtor_sn(&sn_name);
}

#include "machine_poser.inc"

static void initialize_level(void * /*userdata*/, GDExtensionInitializationLevel p_level) {
	if (p_level != GDEXTENSION_INITIALIZATION_SCENE) return;

	g_sn_class = make_sn("HordeStepperNative");
	g_sn_parent = make_sn("RefCounted");

	// Cache engine MethodBinds (hashes verified via Godot 4.7.2 --dump-extension-api)
	auto bind_mb = [](const char *cls, const char *mtd, int64_t hash) -> GDExtensionMethodBindPtr {
		GDStringName c = make_sn(cls);
		GDStringName m = make_sn(mtd);
		GDExtensionMethodBindPtr mb = g_api.get_method_bind(&c, &m, hash);
		g_api.dtor_sn(&c);
		g_api.dtor_sn(&m);
		return mb;
	};
	g_api.mb_is_phys_proc        = bind_mb("Node", "is_physics_processing", 36873697);
	g_api.mb_set_notify_local    = bind_mb("Node3D", "set_notify_local_transform", 2586408642);
	g_api.mb_set_position        = bind_mb("Node3D", "set_position", 3460891852);
	g_api.mb_get_position        = bind_mb("Node3D", "get_position", 3360562783);
	g_api.mb_set_global_position = bind_mb("Node3D", "set_global_position", 3460891852);
	g_api.mb_get_global_position = bind_mb("Node3D", "get_global_position", 3360562783);
	g_api.mb_set_rotation        = bind_mb("Node3D", "set_rotation", 3460891852);
	g_api.mb_get_rotation        = bind_mb("Node3D", "get_rotation", 3360562783);
	g_api.mb_is_on_floor         = bind_mb("CharacterBody3D", "is_on_floor", 36873697);
	g_mb_bone_position           = bind_mb("Skeleton3D", "set_bone_pose_position", 1530502735);
	g_mb_bone_rotation           = bind_mb("Skeleton3D", "set_bone_pose_rotation", 2823819782);

	GDExtensionClassCreationInfo6 ci = {};
	ci.is_virtual = 0;
	ci.is_abstract = 0;
	ci.is_exposed = 1;
	ci.is_runtime = 1;
	ci.create_instance_func = horde_create;
	ci.free_instance_func = horde_free;
	g_api.register_class6(g_library, &g_sn_class, &g_sn_parent, &ci);

	reg_method(&g_sn_class, "set_heightfield", call_set_heightfield, {
		GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY,
		GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY,
		GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
	}, GDEXTENSION_VARIANT_TYPE_NIL);

	reg_method(&g_sn_class, "height_at", call_height_at, {
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
	}, GDEXTENSION_VARIANT_TYPE_FLOAT);

	reg_method(&g_sn_class, "sync_slot", call_sync_slot, {
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY,
		GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
	}, GDEXTENSION_VARIANT_TYPE_NIL);

	reg_method(&g_sn_class, "move_slot", call_move_slot, {
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_INT,
	}, GDEXTENSION_VARIANT_TYPE_NIL);

	reg_method(&g_sn_class, "set_slot_rank", call_set_slot_rank, {
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_INT,
	}, GDEXTENSION_VARIANT_TYPE_NIL);

	reg_method(&g_sn_class, "set_slot_sep", call_set_slot_sep, {
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
	}, GDEXTENSION_VARIANT_TYPE_NIL);

	reg_method(&g_sn_class, "set_slot_shoulder", call_set_slot_shoulder, {
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_INT,
	}, GDEXTENSION_VARIANT_TYPE_NIL);

	reg_method(&g_sn_class, "set_slot_target", call_set_slot_target, {
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
	}, GDEXTENSION_VARIANT_TYPE_NIL);

	reg_method(&g_sn_class, "set_slot_flags", call_set_slot_flags, {
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_INT,
	}, GDEXTENSION_VARIANT_TYPE_NIL);

	reg_method(&g_sn_class, "read_slot_flush", call_read_slot_flush, {
		GDEXTENSION_VARIANT_TYPE_INT,
	}, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);

	reg_method(&g_sn_class, "read_slot_state", call_read_slot_state, {
		GDEXTENSION_VARIANT_TYPE_INT,
	}, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);

	reg_method(&g_sn_class, "read_positions", call_read_positions, {
		GDEXTENSION_VARIANT_TYPE_INT,
	}, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY);

	reg_method(&g_sn_class, "read_snap_positions", call_read_snap_positions, {
		GDEXTENSION_VARIANT_TYPE_INT,
	}, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY);

	reg_method(&g_sn_class, "step_tick", call_step_tick, {
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_INT,
		GDEXTENSION_VARIANT_TYPE_BOOL,
		GDEXTENSION_VARIANT_TYPE_BOOL,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_FLOAT,
		GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY,
		GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY,
		GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY,
		GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY,
		GDEXTENSION_VARIANT_TYPE_ARRAY,
	}, GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY);

	register_machine_poser();
}

static void deinitialize_level(void * /*userdata*/, GDExtensionInitializationLevel p_level) {
	if (p_level != GDEXTENSION_INITIALIZATION_SCENE) return;
	g_api.dtor_sn(&g_sn_class);
	g_api.dtor_sn(&g_sn_parent);
	g_api.dtor_sn(&g_sn_poser);
	delete g_poser_kinds;
	g_poser_kinds = nullptr;
}

} // namespace

#if defined(_WIN32)
#define HORDE_EXPORT __declspec(dllexport)
#else
#define HORDE_EXPORT __attribute__((visibility("default")))
#endif

extern "C" {

HORDE_EXPORT GDExtensionBool horde_stepper_init(
		GDExtensionInterfaceGetProcAddress p_get_proc_address,
		GDExtensionClassLibraryPtr p_library,
		GDExtensionInitialization *r_initialization) {
	refuse_tool_start_on_real_saves();
	g_library = p_library;
	auto load = [&](auto &fn, const char *name) {
		fn = reinterpret_cast<std::remove_reference_t<decltype(fn)>>(p_get_proc_address(name));
	};

	load(g_api.sn_new_latin1, "string_name_new_with_latin1_chars");
	load(g_api.str_new_latin1, "string_new_with_latin1_chars");
	load(g_api.get_destructor, "variant_get_ptr_destructor");
	load(g_api.get_constructor, "variant_get_ptr_constructor");
	load(g_api.get_builtin_method, "variant_get_ptr_builtin_method");
	load(g_api.get_to_variant, "get_variant_from_type_constructor");
	load(g_api.get_from_variant, "get_variant_to_type_constructor");
	load(g_api.variant_destroy, "variant_destroy");
	load(g_api.variant_get_type, "variant_get_type");
	load(g_api.pfa_index, "packed_float32_array_operator_index");
	load(g_api.pfa_index_const, "packed_float32_array_operator_index_const");
	load(g_api.pf64_index, "packed_float64_array_operator_index");
	load(g_api.pf64_index_const, "packed_float64_array_operator_index_const");
	load(g_api.pia_index, "packed_int32_array_operator_index");
	load(g_api.pia_index_const, "packed_int32_array_operator_index_const");
	load(g_api.pba_index_const, "packed_byte_array_operator_index_const");
	load(g_api.array_index, "array_operator_index");
	load(g_api.construct_obj3, "classdb_construct_object3");
	load(g_api.get_method_bind, "classdb_get_method_bind");
	load(g_api.register_class6, "classdb_register_extension_class6");
	load(g_api.register_method, "classdb_register_extension_class_method");
	load(g_api.object_set_instance, "object_set_instance");
	load(g_api.object_set_binding, "object_set_instance_binding");
	load(g_api.object_from_id, "object_get_instance_from_id");
	load(g_api.ptrcall, "object_method_bind_ptrcall");

	g_api.dtor_sn   = g_api.get_destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
	g_api.dtor_str  = g_api.get_destructor(GDEXTENSION_VARIANT_TYPE_STRING);
	g_api.dtor_arr  = g_api.get_destructor(GDEXTENSION_VARIANT_TYPE_ARRAY);
	g_api.dtor_pfa  = g_api.get_destructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY);
	g_api.dtor_pf64 = g_api.get_destructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);
	g_api.dtor_pia  = g_api.get_destructor(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY);
	g_api.dtor_pba  = g_api.get_destructor(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);

	g_api.ctor_pfa_default  = g_api.get_constructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, 0);
	g_api.ctor_pf64_default = g_api.get_constructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY, 0);
	g_api.ctor_pia_default  = g_api.get_constructor(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY, 0);

	GDStringName sn_size = make_sn("size");
	GDStringName sn_resize = make_sn("resize");
	g_api.arr_size    = g_api.get_builtin_method(GDEXTENSION_VARIANT_TYPE_ARRAY, &sn_size, 3173160232);
	g_api.pfa_size    = g_api.get_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, &sn_size, 3173160232);
	g_api.pfa_resize  = g_api.get_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, &sn_resize, 848867239);
	g_api.pf64_size   = g_api.get_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY, &sn_size, 3173160232);
	g_api.pf64_resize = g_api.get_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY, &sn_resize, 848867239);
	g_api.pia_size    = g_api.get_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY, &sn_size, 3173160232);
	g_api.pia_resize  = g_api.get_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY, &sn_resize, 848867239);
	g_api.pba_size    = g_api.get_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY, &sn_size, 3173160232);
	g_api.dtor_sn(&sn_size);
	g_api.dtor_sn(&sn_resize);

	g_api.to_var_bool  = g_api.get_to_variant(GDEXTENSION_VARIANT_TYPE_BOOL);
	g_api.to_var_int   = g_api.get_to_variant(GDEXTENSION_VARIANT_TYPE_INT);
	g_api.to_var_float = g_api.get_to_variant(GDEXTENSION_VARIANT_TYPE_FLOAT);
	g_api.to_var_pfa   = g_api.get_to_variant(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY);
	g_api.to_var_pf64  = g_api.get_to_variant(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);
	g_api.to_var_pia   = g_api.get_to_variant(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY);

	g_api.from_var_bool  = g_api.get_from_variant(GDEXTENSION_VARIANT_TYPE_BOOL);
	g_api.from_var_int   = g_api.get_from_variant(GDEXTENSION_VARIANT_TYPE_INT);
	g_api.from_var_float = g_api.get_from_variant(GDEXTENSION_VARIANT_TYPE_FLOAT);
	g_api.from_var_arr   = g_api.get_from_variant(GDEXTENSION_VARIANT_TYPE_ARRAY);
	g_api.from_var_pfa   = g_api.get_from_variant(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY);
	g_api.from_var_pf64  = g_api.get_from_variant(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);
	g_api.from_var_pia   = g_api.get_from_variant(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY);
	g_api.from_var_pba   = g_api.get_from_variant(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);

	r_initialization->initialize = initialize_level;
	r_initialization->deinitialize = deinitialize_level;
	r_initialization->userdata = nullptr;
	r_initialization->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
	return 1;
}

} // extern "C"
