Run every changed test directly at the base and at the head:
- Each of the 28 tests and scrap_pickup with no arguments.
- dress_mds with `-- --mds-model-dir=` set to a scratch copy without bed_floor.glb, and again set to a copy with an over-budget cut_face_long.glb.
- dress_cua with `-- --cua-break=missing-node`, and again with `-- --cua-break=missing-clip`.
- dress_mdm with `MDM_ASSET_ROOT` set to a copy without breach_tab.glb.

Also run `python3 -m py_compile sketches/core-loop/tools/blender/dig_stone/verify.py`. Run `npm run sketch:fast -- --base origin/entropy/gate --dry-run` and confirm that it picks all 29 changed tests. If it misses dress_wog_test or dress_wog_fallback_test, make an extra call: `npm run sketch:fast -- --base origin/entropy/gate --base-check --test dress_wog_test --test dress_wog_fallback_test`. No formal model covers these files.
