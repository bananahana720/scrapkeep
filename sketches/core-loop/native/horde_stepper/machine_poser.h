// The two loops of a machine's pose: mix it between the pose it comes from and the one it goes to, then put what it
// does by itself on top and set its bones. machine_bones.gd is the same in script: a change belongs in both, and
// machine_bones_native_test.gd holds them against each other. Included by horde_stepper.cpp, inside its namespace.
//
// It runs on the thread that calls it and sets bones only through Skeleton3D's own methods.
// Like GDScript, single numbers are float64 here, and vectors and quaternions are float32.

struct V3 { float x = 0.0f, y = 0.0f, z = 0.0f; };
struct Quat { float x = 0.0f, y = 0.0f, z = 0.0f, w = 1.0f; };

static inline V3 operator+(const V3 &a, const V3 &b) { return { a.x + b.x, a.y + b.y, a.z + b.z }; }
static inline V3 operator-(const V3 &a, const V3 &b) { return { a.x - b.x, a.y - b.y, a.z - b.z }; }

static inline Quat operator*(const Quat &q, const Quat &p) {
	return {
		q.w * p.x + q.x * p.w + q.y * p.z - q.z * p.y,
		q.w * p.y + q.y * p.w + q.z * p.x - q.x * p.z,
		q.w * p.z + q.z * p.w + q.x * p.y - q.y * p.x,
		q.w * p.w - q.x * p.x - q.y * p.y - q.z * p.z,
	};
}

static inline V3 cross(const V3 &a, const V3 &b) {
	return { a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x };
}

static inline V3 operator*(const Quat &q, const V3 &v) {
	const V3 u = { q.x, q.y, q.z };
	const V3 uv = cross(u, v);
	const V3 uuv = cross(u, uv);
	return { v.x + ((uv.x * q.w) + uuv.x) * 2.0f, v.y + ((uv.y * q.w) + uuv.y) * 2.0f, v.z + ((uv.z * q.w) + uuv.z) * 2.0f };
}

static inline V3 mixed(const V3 &a, const V3 &b, double weight) {
	const float w = static_cast<float>(weight);
	return { a.x + (b.x - a.x) * w, a.y + (b.y - a.y) * w, a.z + (b.z - a.z) * w };
}

static inline Quat mixed(const Quat &a, const Quat &to, double weight) {
	const float w = static_cast<float>(weight);
	float cosom = a.x * to.x + a.y * to.y + a.z * to.z + a.w * to.w;
	Quat b = to;
	if (cosom < 0.0f) {
		cosom = -cosom;
		b = { -to.x, -to.y, -to.z, -to.w };
	}
	float from = 1.0f - w;
	float into = w;
	if (1.0f - cosom > 0.00001f) {
		const float omega = std::acos(cosom);
		const float sinom = std::sin(omega);
		from = static_cast<float>(std::sin((1.0 - w) * omega) / sinom);
		into = std::sin(w * omega) / sinom;
	}
	return { from * a.x + into * b.x, from * a.y + into * b.y, from * a.z + into * b.z, from * a.w + into * b.w };
}

static inline Quat turned(const V3 &axis, double angle) {
	const float length = std::sqrt(axis.x * axis.x + axis.y * axis.y + axis.z * axis.z);
	const float half = static_cast<float>(angle) * 0.5f;
	const float s = std::sin(half) / length;
	return { axis.x * s, axis.y * s, axis.z * s, std::cos(half) };
}

static constexpr V3 RIGHT = { 1.0f, 0.0f, 0.0f };
static constexpr V3 UP = { 0.0f, 1.0f, 0.0f };
static constexpr V3 BACK = { 0.0f, 0.0f, 1.0f };

static inline double clampd(double v, double lo, double hi) { return v < lo ? lo : (v > hi ? hi : v); }
static inline double lerpd(double a, double b, double t) { return a + (b - a) * t; }
static inline double fposmodd(double x, double y) {
	double value = std::fmod(x, y);
	if ((value < 0.0 && y > 0.0) || (value > 0.0 && y < 0.0)) value += y;
	return value + 0.0;
}
static inline double smoothd(double from, double to, double x) {
	const double s = clampd((x - from) / (to - from), 0.0, 1.0);
	return s * s * (3.0 - 2.0 * s);
}
static inline double towards(double from, double to, double most) {
	return std::fabs(to - from) <= most ? to : from + (to > from ? most : -most);
}

// Every machine of a kind shares these. machine_bones.gd writes them in this order in _packed().
struct PoserKind {
	struct Bone {
		V3 origin;
		Quat into, own;
		double roll = 0.0, late = 0.0;
		bool lands = false;
		// What a lamp swarm or a prop crew does with it on its way: PART_*, and which of its three.
		int32_t part = 0;
		double nth = 0.0;
		// The side its wing beats to, or 0. Which link of the tail it is, or -1.
		double wing = 0.0, tail = -1.0;
		bool waits = false;
		V3 wait_axis;
		double wait_turn = 0.0, wait_s = 1.0;
	};
	struct Joint { int32_t bone; V3 pivot; };
	struct Foot { int32_t bone; V3 at; double radius; std::vector<Joint> joints; };
	struct Pose { std::vector<V3> off; std::vector<Quat> rot; };

	int32_t root = 0, sway = -1, sprung = -1, head = -1, give = -1, whirl = -1, reel = -1, spin = -1;
	bool hoisted = false, throws = false, shuffles = false, prop = false, lamp = false;
	double trail = 1.0, weight = 0.0;
	std::vector<Bone> bones;
	std::vector<Foot> feet;
	std::vector<Pose> poses;
};

constexpr int32_t PART_CANOPY = 1;
constexpr int32_t PART_LOOK = 2;
constexpr int32_t PART_LAMP_ARM = 3;
constexpr int32_t PART_LAMP = 4;

constexpr int64_t POSE_WINDS = 1;
constexpr int64_t POSE_STRIKES = 2;
constexpr int64_t POSE_HAULS = 4;
constexpr int64_t POSE_PLANTED = 8;
constexpr int64_t POSE_RED = 16;
constexpr int64_t POSE_HUNG = 32;
constexpr int64_t POSE_REELS = 64;

// Made and freed with the class: the engine unloads the library before the process ends, so nothing here may have a
// destructor of its own that runs at the exit.
std::unordered_map<int64_t, std::shared_ptr<PoserKind>> *g_poser_kinds = nullptr;
GDStringName g_sn_poser;
GDExtensionMethodBindPtr g_mb_bone_position = nullptr;
GDExtensionMethodBindPtr g_mb_bone_rotation = nullptr;
GDExtensionTypeFromVariantConstructorFunc g_from_var_v2 = nullptr;
GDExtensionTypeFromVariantConstructorFunc g_from_var_v3 = nullptr;
GDExtensionTypeFromVariantConstructorFunc g_from_var_quat = nullptr;

struct MachinePoser {
	std::shared_ptr<PoserKind> kind;
	uint64_t skeleton_id = 0;
	std::vector<V3> off, from_off, wound_off, slide, stir_off;
	std::vector<Quat> rot, from_rot, wound_rot, stir_rot;
	std::vector<uint8_t> stirred;
	std::vector<float> wheel;
	int64_t goal = 0, near_pose = 0, top = 0, blow_pose = 0, flags = 0;
	double throws_at = 1.0, reach = 1.0, progress = 0.0, beat = 0.0, motion = 1.0;
	bool led = false;

	void settle(int64_t rest) {
		const PoserKind::Pose &pose = kind->poses[rest];
		const size_t n = kind->bones.size();
		off = from_off = wound_off = pose.off;
		rot = from_rot = wound_rot = pose.rot;
		slide.resize(n);
		stir_off.assign(n, V3());
		stir_rot.assign(n, Quat());
		stirred.assign(n, 0);
		wheel.assign(n, 0.0f);
	}

	double pull(double late) const {
		const double behind = 0.06 * kind->trail;
		const double cocked = 0.9 * throws_at * (kind->throws ? 0.86 : 1.0) - behind;
		const double teeth = clampd((progress - behind * late) / cocked, 0.0, 1.0) * 5.0;
		return (std::floor(teeth) + smoothd(0.0, 0.5, fposmodd(teeth, 1.0))) / 5.0;
	}

	double blow(double late, bool lands) const {
		const double from = led ? -0.024 * kind->weight * (1.0 - late) : 0.03 * late * kind->trail;
		const double there = led ? 0.06 * std::sqrt(late) : from + 0.06;
		if (beat < there) {
			const double way = clampd((beat - from) / (there - from), 0.0, 1.0);
			return way * way;
		}
		const double on = beat - there;
		const double swing = kind->trail * 0.09 * std::sin(on / (0.034 * kind->weight) * TAU_D) * std::exp(-16.0 * on) * motion;
		return lands ? 1.0 - std::fabs(swing) : 1.0 + swing;
	}

	void aim(double tug) {
		const PoserKind::Pose &to = kind->poses[goal];
		const PoserKind::Pose &near_to = kind->poses[near_pose];
		const PoserKind::Pose &swung = kind->poses[top];
		const PoserKind::Pose &struck = kind->poses[blow_pose];
		const bool winds = flags & POSE_WINDS;
		const bool strikes = flags & POSE_STRIKES;
		const bool hauls = flags & POSE_HAULS;
		const double trail = kind->trail;
		for (size_t i = 0; i < off.size(); ++i) {
			const PoserKind::Bone &bone = kind->bones[i];
			const double late = bone.late;
			V3 o = to.off[i];
			Quat r = to.rot[i];
			if (winds || hauls) {
				const double way = winds ? pull(late) : 1.0 - tug;
				o = mixed(near_to.off[i], o, way);
				r = mixed(near_to.rot[i], r, way);
			}
			if (winds && kind->throws) {
				const double from = lerpd(0.86, 1.0, 0.4 * late * trail);
				const double swing = clampd((progress - from) / (lerpd(0.86, 1.0, 1.0 - 0.5 * (1.0 - late) * trail) - from), 0.0, 1.0);
				o = mixed(o, swung.off[i], swing * swing);
				r = mixed(r, swung.rot[i], swing * swing);
			}
			const double mix = strikes ? blow(late, bone.lands) : smoothd(0.3 * trail * late, 1.0 - 0.3 * trail * (1.0 - late), reach);
			off[i] = mixed(from_off[i], o, mix);
			rot[i] = mixed(from_rot[i], r, mix);
			if (winds) {
				wound_off[i] = off[i];
				wound_rot[i] = rot[i];
				if (led) {
					const double sets_off = blow(late, false);
					off[i] = mixed(off[i], struck.off[i], sets_off);
					rot[i] = mixed(rot[i], struck.rot[i], sets_off);
				}
			}
		}
	}

	double sunk(const V3 &root_off, const Quat &root_rot) const {
		double low = 0.0;
		const double middle = static_cast<double>(kind->bones[kind->root].origin.y) + static_cast<double>(root_off.y);
		for (const PoserKind::Foot &foot : kind->feet) {
			V3 at = foot.at;
			if (foot.bone != kind->root) at = at + off[foot.bone];
			for (const PoserKind::Joint &joint : foot.joints) {
				at = joint.pivot + off[joint.bone] + rot[joint.bone] * (at - joint.pivot);
			}
			low = std::min(low, middle + static_cast<double>((root_rot * at).y) - foot.radius);
		}
		return -low;
	}

	static inline void rise(V3 &v, double by) { v.y = static_cast<float>(static_cast<double>(v.y) + by); }

	struct Show {
		double clock, clip_time, speed, strain, waits, give, whirl, lag, reeled, spin, planted, tick;
		GDVector2 lean, head;
		Quat askew;
	};

	double write(const Show &s) {
		GDExtensionObjectPtr skeleton = g_api.object_from_id(skeleton_id);
		if (!skeleton) return s.planted;
		const PoserKind &k = *kind;
		const double lean_x = s.lean.x, lean_y = s.lean.y;
		const double fast = std::fabs(s.speed);
		const bool winds = flags & POSE_WINDS;
		const bool drives = fast > 0.25 && !winds && !(flags & POSE_STRIKES);
		const bool flat = drives && !(flags & POSE_HUNG);
		const bool prop_walk = k.prop && flat;
		const bool lamp_walk = k.lamp && flat;
		const double gait = k.shuffles && drives ? clampd(fast / 3.8, 0.0, 1.35) * motion : 0.0;
		const double flat_gait = prop_walk || lamp_walk ? clampd(fast / 3.4, 0.0, 1.2) * motion : 0.0;
		double beat_at = 0.0, step_side = 0.0, step_lift = 0.0, lag_side = 0.0;
		if (gait > 0.0) {
			beat_at = fposmodd(s.clock * 4.4, TAU_D);
			step_side = std::tanh(std::sin(beat_at) * 3.5);
			step_lift = std::pow(std::fabs(std::cos(beat_at)), 0.7);
			lag_side = std::tanh(std::sin(beat_at - 0.85) * 3.2);
		}
		double shove_phase = 0.0, shove_push = 0.0, roof_lag = 0.0;
		if (prop_walk) {
			shove_phase = fposmodd(s.clock * 1.05, 1.0);
			shove_push = (1.0 - std::exp(-shove_phase * 8.0)) * (1.0 - shove_phase) * 0.16 * flat_gait;
			roof_lag = std::sin(std::max(0.0, shove_phase - 0.14) * TAU_D) * (5.0 * DEG_D) * flat_gait;
		}
		const double lamp_cycle = s.clock * 5.2;
		const double beats = ((flags & POSE_RED) ? 0.0 : 1.0) * motion;
		double planted = s.planted;
		const int32_t n = static_cast<int32_t>(off.size());
		for (int32_t i = 0; i < n; ++i) {
			const PoserKind::Bone &bone = k.bones[i];
			V3 o = off[i];
			Quat r = rot[i];
			if (i == k.root) {
				double shake = 0.0;
				if (winds) shake = 0.010 * reach * std::sin(s.clock * 70.0) * motion;
				if ((flags & POSE_REELS) && s.clip_time < 0.8) {
					shake += 0.24 * std::sin(s.clip_time / 0.8 * 2.0 * TAU_D) * (1.0 - s.clip_time / 0.8) * motion;
				}
				if (s.strain > 0.0) {
					shake += 0.045 * s.strain * std::sin(s.clock * 34.0) * motion;
					rise(o, 0.1 * s.strain * motion);
				}
				if (gait > 0.0) {
					r = turned(UP, step_side * 0.14 * gait) * turned(RIGHT, lean_x + (step_lift - 0.5) * 0.08 * gait)
							* turned(BACK, lean_y + shake + step_side * 0.13 * gait) * r;
					rise(o, step_lift * 0.15 * gait);
				} else if (prop_walk) {
					o.z = static_cast<float>(static_cast<double>(o.z) - shove_push);
					r = turned(RIGHT, lean_x * 0.25) * turned(BACK, shake) * r;
				} else if (lamp_walk) {
					const double leg_turn = std::sin(lamp_cycle) * 0.07 * flat_gait;
					const double leg_push = std::fabs(std::cos(lamp_cycle * 1.5)) * 0.06 * flat_gait;
					o.z = static_cast<float>(static_cast<double>(o.z) - leg_push);
					r = turned(UP, leg_turn) * turned(RIGHT, lean_x * 0.35 + std::sin(lamp_cycle * 1.5) * 0.025 * flat_gait)
							* turned(BACK, shake + std::cos(lamp_cycle) * 0.022 * flat_gait) * r;
				} else {
					const double jolt = std::sin(s.clock * 23.0) * std::min(fast, 8.0) * 0.0016 * motion;
					r = turned(RIGHT, lean_x + jolt) * turned(BACK, lean_y + shake) * r;
					rise(o, std::fabs(jolt) * 1.5);
				}
			} else if (prop_walk && bone.part == PART_CANOPY) {
				r = turned(RIGHT, roof_lag) * turned(BACK, std::sin(shove_phase * TAU_D - 0.6) * (2.2 * DEG_D) * flat_gait) * r;
			} else if (lamp_walk && bone.part == PART_LOOK) {
				r = turned(RIGHT, std::sin(lamp_cycle * 1.5 - 0.4) * (9.0 * DEG_D) * flat_gait) * r;
			} else if (lamp_walk && bone.part == PART_LAMP_ARM) {
				const double phase = lamp_cycle + bone.nth * TAU_D / 3.0;
				r = turned(RIGHT, std::sin(phase) * (8.0 * DEG_D) * flat_gait) * turned(UP, std::cos(phase) * (6.0 * DEG_D) * flat_gait) * r;
			} else if (lamp_walk && bone.part == PART_LAMP) {
				const double phase = lamp_cycle + bone.nth * TAU_D / 3.0 - 0.55;
				r = turned(RIGHT, std::sin(phase) * (10.0 * DEG_D) * flat_gait) * r;
			} else if (i == k.sway && gait > 0.0) {
				r = turned(BACK, -lag_side * 0.24 * gait) * turned(RIGHT, std::sin(beat_at * 2.0 - 0.7) * 0.11 * gait) * r;
			} else if (i == k.sprung) {
				r = turned(RIGHT, lean_x * 2.3) * turned(BACK, lean_y * 2.3) * r;
			} else if (i == k.head) {
				r = turned(UP, s.head.x) * turned(RIGHT, s.head.y) * r;
			}
			if (s.waits > 0.0 && bone.waits) {
				r = turned(bone.wait_axis, bone.wait_turn * std::sin(s.clock / bone.wait_s * TAU_D) * smoothd(0.0, 1.0, s.waits) * motion) * r;
			}
			if (i == k.give && s.give != 0.0) {
				if (k.hoisted) rise(o, s.give);
				else r = turned(UP, s.give) * r;
			}
			o = o + slide[i];
			if (stirred[i]) {
				r = r * stir_rot[i];
				o = o + stir_off[i];
			}
			if (i == k.whirl) r = r * turned(BACK, s.whirl) * turned(RIGHT, s.lag);
			else if (i == k.reel) r = turned(RIGHT, s.reeled) * r;
			if (s.spin != 0.0 && i == k.spin) {
				r = r * turned(UP, s.spin);
			} else if (bone.wing != 0.0) {
				r = r * turned(BACK, 0.11 * std::sin(s.clock * 4.2) * bone.wing * beats);
			} else if (bone.tail >= 0.0) {
				r = r * turned(UP, 0.26 * std::sin(s.clock * 6.0 - 1.1 * bone.tail) * motion);
			}
			if (i == k.root) {
				planted = (flags & POSE_PLANTED) ? towards(planted, sunk(o, r) * (winds ? smoothd(0.0, 1.0, reach) : 1.0), 8.0 * s.tick)
						: std::max(0.0, planted - 0.8 * s.tick);
				rise(o, planted);
			}
			if (wheel[i] != 0.0f) r = r * turned(RIGHT, wheel[i]);
			if (i == k.head) r = s.askew * r;
			const V3 at = bone.origin + bone.into * o;
			const Quat turn = bone.into * r * bone.own;
			const int64_t index = i;
			// Every bone each time: a wreck that takes this skeleton over writes to it too.
			const void *place[2] = { &index, &at };
			g_api.ptrcall(g_mb_bone_position, skeleton, place, nullptr);
			const void *turning[2] = { &index, &turn };
			g_api.ptrcall(g_mb_bone_rotation, skeleton, turning, nullptr);
		}
		return planted;
	}
};

static GDExtensionObjectPtr poser_create(void *, GDExtensionBool) {
	GDExtensionObjectPtr obj = g_api.construct_obj3(&g_sn_parent);
	auto *self = new MachinePoser();
	g_api.object_set_instance(obj, &g_sn_poser, self);
	static const GDExtensionInstanceBindingCallbacks kCallbacks = { nullptr, nullptr, nullptr };
	g_api.object_set_binding(obj, g_library, self, &kCallbacks);
	return obj;
}

static void poser_free(void *, GDExtensionClassInstancePtr p_instance) {
	delete reinterpret_cast<MachinePoser *>(p_instance);
}

// Reads the arguments of one call from first to last.
struct PoserArgs {
	const GDExtensionConstVariantPtr *at;
	GDExtensionVariantPtr next() { return const_cast<GDExtensionVariantPtr>(*at++); }
	double number() { double v = 0.0; g_api.from_var_float(&v, next()); return v; }
	int64_t whole() { int64_t v = 0; g_api.from_var_int(&v, next()); return v; }
	bool yes() { GDExtensionBool v = 0; g_api.from_var_bool(&v, next()); return v != 0; }
	GDVector2 v2() { GDVector2 v = {}; g_from_var_v2(&v, next()); return v; }
	V3 v3() { V3 v; g_from_var_v3(&v, next()); return v; }
	Quat quat() { Quat v; g_from_var_quat(&v, next()); return v; }
};

typedef void (*PoserCall)(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr ret);

// Every method: refuses a wrong number of arguments, and any call but define() and begin() before it has a kind.
template <int COUNT, bool NEEDS_KIND, PoserCall CALL>
static void poser_call(void *, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr *p_args,
		GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
	auto *self = reinterpret_cast<MachinePoser *>(p_inst);
	if (argc != COUNT) {
		r_err->error = argc < COUNT ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;
		r_err->expected = COUNT;
		return;
	}
	if (NEEDS_KIND && !self->kind) { r_err->error = GDEXTENSION_CALL_ERROR_INSTANCE_IS_NULL; return; }
	PoserArgs args = { p_args };
	CALL(*self, args, r_ret);
	r_err->error = GDEXTENSION_CALL_OK;
}

// define(id, facts): a kind, as _packed() in machine_bones.gd writes it.
static void poser_define(MachinePoser &, PoserArgs &args, GDExtensionVariantPtr) {
	const int64_t id = args.whole();
	GDPackedArray packed;
	g_api.from_var_pf64(&packed, args.next());
	const int64_t size = builtin_size(g_api.pf64_size, &packed);
	const double *facts = size > 0 ? g_api.pf64_index_const(&packed, 0) : nullptr;
	int64_t read = 0;
	// Past the end it reads zeros and counts on, so a list of the wrong length is known by its count.
	auto number = [&]() { const int64_t at = read++; return at < size ? facts[at] : 0.0; };
	auto whole = [&number]() { return static_cast<int32_t>(number()); };
	auto single = [&number]() { return static_cast<float>(number()); };
	auto v3 = [&single]() { V3 v; v.x = single(); v.y = single(); v.z = single(); return v; };
	auto quat = [&single]() { Quat q; q.x = single(); q.y = single(); q.z = single(); q.w = single(); return q; };
	auto kind = std::make_shared<PoserKind>();
	const int32_t bones = whole(), feet = whole(), poses = whole();
	for (int32_t *bone : { &kind->root, &kind->sway, &kind->sprung, &kind->head, &kind->give, &kind->whirl, &kind->reel, &kind->spin }) *bone = whole();
	for (bool *is : { &kind->hoisted, &kind->throws, &kind->shuffles, &kind->prop, &kind->lamp }) *is = number() != 0.0;
	kind->trail = number();
	kind->weight = number();
	for (int32_t i = 0; i < bones; ++i) {
		PoserKind::Bone bone;
		bone.origin = v3();
		bone.into = quat();
		bone.own = quat();
		bone.roll = number();
		bone.late = number();
		bone.lands = number() != 0.0;
		bone.part = whole();
		bone.nth = number();
		bone.wing = number();
		bone.tail = number();
		bone.waits = number() != 0.0;
		bone.wait_axis = v3();
		bone.wait_turn = number();
		bone.wait_s = number();
		kind->bones.push_back(bone);
	}
	for (int32_t i = 0; i < feet; ++i) {
		PoserKind::Foot foot;
		foot.bone = whole();
		foot.at = v3();
		foot.radius = number();
		for (int32_t joints = whole(); joints > 0; --joints) {
			PoserKind::Joint joint;
			joint.bone = whole();
			joint.pivot = v3();
			foot.joints.push_back(joint);
		}
		kind->feet.push_back(foot);
	}
	for (int32_t p = 0; p < poses; ++p) {
		PoserKind::Pose pose;
		for (int32_t i = 0; i < bones; ++i) {
			pose.off.push_back(v3());
			pose.rot.push_back(quat());
		}
		kind->poses.push_back(pose);
	}
	g_api.dtor_pf64(&packed);
	// No kind, no pose: begin() then leaves the machine without one, and every call after it is an error that is seen.
	const bool whole_list = read == size && bones > 0 && poses > 0 && kind->root >= 0 && kind->root < bones;
	(*g_poser_kinds)[id] = whole_list ? kind : nullptr;
}

static void poser_begin(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr) {
	const auto found = g_poser_kinds->find(args.whole());
	self.kind = found == g_poser_kinds->end() ? nullptr : found->second;
	self.skeleton_id = static_cast<uint64_t>(args.whole());
	if (self.kind) self.settle(0);
}

// A pose by its place in the row. One that is not there is the first.
static int64_t pose_of(const MachinePoser &self, PoserArgs &args) {
	const int64_t pose = args.whole();
	return pose >= 0 && pose < static_cast<int64_t>(self.kind->poses.size()) ? pose : 0;
}

static void poser_settle(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr) { self.settle(pose_of(self, args)); }

static void poser_poses(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr) {
	self.goal = pose_of(self, args);
	self.near_pose = pose_of(self, args);
	self.top = pose_of(self, args);
	self.blow_pose = pose_of(self, args);
	self.flags = args.whole();
}

static void poser_leave(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr) {
	const bool wound = args.yes();
	self.from_off = wound ? self.wound_off : self.off;
	self.from_rot = wound ? self.wound_rot : self.rot;
}

static void poser_tip_over(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr) {
	if (self.kind->whirl < 0) return;
	Quat &from = self.from_rot[self.kind->whirl];
	from = from * turned(BACK, args.number()) * turned(UP, TAU_D / 2.0);
}

static void poser_drive(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr) {
	const double went = args.number();
	const double spins = args.number();
	const bool all_loose = args.yes();
	const int64_t loose = args.whole();
	for (size_t i = 0; i < self.wheel.size(); ++i) {
		const double roll = self.kind->bones[i].roll;
		if (roll > 0.0) {
			const double turn = all_loose || static_cast<int64_t>(i) == loose ? spins : went / roll;
			self.wheel[i] = static_cast<float>(fposmodd(static_cast<double>(self.wheel[i]) + turn, TAU_D));
		}
	}
}

static void poser_turn(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr) {
	const int64_t bone = args.whole();
	if (bone >= 0 && bone < static_cast<int64_t>(self.wheel.size())) self.wheel[bone] = static_cast<float>(args.number());
}

static void poser_slide(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr) {
	const int64_t bone = args.whole();
	if (bone >= 0 && bone < static_cast<int64_t>(self.slide.size())) self.slide[bone] = args.v3();
}

static void poser_stir(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr) {
	const int64_t bone = args.whole();
	if (bone < 0 || bone >= static_cast<int64_t>(self.stirred.size())) return;
	self.stir_rot[bone] = args.quat();
	self.stir_off[bone] = args.v3();
	self.stirred[bone] = 1;
}

static void poser_aim(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr) {
	self.reach = args.number();
	self.progress = args.number();
	self.beat = args.number();
	self.led = args.yes();
	const double tug = args.number();
	self.throws_at = args.number();
	self.motion = args.number();
	self.aim(tug);
}

static void poser_write(MachinePoser &self, PoserArgs &args, GDExtensionVariantPtr ret) {
	MachinePoser::Show show;
	self.reach = args.number();
	self.motion = args.number();
	show.clock = args.number();
	show.clip_time = args.number();
	show.speed = args.number();
	show.lean = args.v2();
	show.head = args.v2();
	show.askew = args.quat();
	show.strain = args.number();
	show.waits = args.number();
	show.give = args.number();
	show.whirl = args.number();
	show.lag = args.number();
	show.reeled = args.number();
	show.spin = args.number();
	show.planted = args.number();
	show.tick = args.number();
	double planted = self.write(show);
	g_api.to_var_float(ret, &planted);
}

static void register_machine_poser() {
	g_poser_kinds = new std::unordered_map<int64_t, std::shared_ptr<PoserKind>>();
	g_sn_poser = make_sn("MachinePoserNative");
	g_from_var_v2 = g_api.get_from_variant(GDEXTENSION_VARIANT_TYPE_VECTOR2);
	g_from_var_v3 = g_api.get_from_variant(GDEXTENSION_VARIANT_TYPE_VECTOR3);
	g_from_var_quat = g_api.get_from_variant(GDEXTENSION_VARIANT_TYPE_QUATERNION);
	GDExtensionClassCreationInfo6 ci = {};
	ci.is_exposed = 1;
	ci.is_runtime = 1;
	ci.create_instance_func = poser_create;
	ci.free_instance_func = poser_free;
	g_api.register_class6(g_library, &g_sn_poser, &g_sn_parent, &ci);

	constexpr auto F = GDEXTENSION_VARIANT_TYPE_FLOAT;
	constexpr auto I = GDEXTENSION_VARIANT_TYPE_INT;
	constexpr auto B = GDEXTENSION_VARIANT_TYPE_BOOL;
	constexpr auto V2 = GDEXTENSION_VARIANT_TYPE_VECTOR2;
	constexpr auto VEC3 = GDEXTENSION_VARIANT_TYPE_VECTOR3;
	constexpr auto Q = GDEXTENSION_VARIANT_TYPE_QUATERNION;
	constexpr auto NONE = GDEXTENSION_VARIANT_TYPE_NIL;
	reg_method(&g_sn_poser, "define", poser_call<2, false, poser_define>, { I, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY }, NONE);
	reg_method(&g_sn_poser, "begin", poser_call<2, false, poser_begin>, { I, I }, NONE);
	reg_method(&g_sn_poser, "settle", poser_call<1, true, poser_settle>, { I }, NONE);
	reg_method(&g_sn_poser, "poses", poser_call<5, true, poser_poses>, { I, I, I, I, I }, NONE);
	reg_method(&g_sn_poser, "leave", poser_call<1, true, poser_leave>, { B }, NONE);
	reg_method(&g_sn_poser, "tip_over", poser_call<1, true, poser_tip_over>, { F }, NONE);
	reg_method(&g_sn_poser, "drive", poser_call<4, true, poser_drive>, { F, F, B, I }, NONE);
	reg_method(&g_sn_poser, "turn", poser_call<2, true, poser_turn>, { I, F }, NONE);
	reg_method(&g_sn_poser, "slide", poser_call<2, true, poser_slide>, { I, VEC3 }, NONE);
	reg_method(&g_sn_poser, "stir", poser_call<3, true, poser_stir>, { I, Q, VEC3 }, NONE);
	reg_method(&g_sn_poser, "aim", poser_call<7, true, poser_aim>, { F, F, F, B, F, F, F }, NONE);
	reg_method(&g_sn_poser, "write", poser_call<17, true, poser_write>, { F, F, F, F, F, V2, V2, Q, F, F, F, F, F, F, F, F, F }, F);
}
