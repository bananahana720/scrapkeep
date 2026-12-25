import not clean: BOTH passes crashed (exit 134, SIGABRT) while importing tailwater_window.glb

Commit tested: ecd4397e3923d26fb2d47a21b54de39c881c27fc

## A. Import

- Pass 1 and pass 2: `--headless --editor --import`, both exit 134 with the same errors.
- `.godot/imported` holds NO file for `tailwater_window.glb`.
- The crash stops the import: 1,998 of 3,311 GLB files have an imported scene, so 1,313 do not. `.godot/uid_cache.bin` was never written.
- Likely cause, read from the file itself: mesh `tailwater_window-col` has 2,570 POSITION values but 1,586 NORMAL and COLOR_0 values, and its indices reach 2,569. In the old model (accca08c) all three are 1,586.
- `npm run sketch:lint` passes on this file (0 model errors), so it does not catch the mismatch.

Last 30 lines before the crash in pass 2. They name `tailwater_window.glb` (the file in progress at the crash) and `w1_block_c_lod1.glb`, `w1_block_c_lod2.glb` (both finished):

```
[   0% ] import | Started Import Scene (104 steps)
[   0% ] import | Importing Scene...
[   1% ] import | Running Custom Script...
[  99% ] import | Saving...
[ DONE ] import

[  49% ] reimport | w1_block_c_lod1.glb
[   0% ] import | Started Import Scene (104 steps)
[   0% ] import | Importing Scene...
[   1% ] import | Running Custom Script...
[  99% ] import | Saving...
[ DONE ] import

[  49% ] reimport | w1_block_c_lod2.glb
[   0% ] import | Started Import Scene (104 steps)
[   0% ] import | Importing Scene...
[   1% ] import | Running Custom Script...
[  99% ] import | Saving...
[ DONE ] import

[  49% ] reimport | tailwater_window.glb
[   0% ] import | Started Import Scene (104 steps)
[   0% ] import | Importing Scene...
ERROR: Condition "last_index >= p_source.size()" is true. Returning: ret
   at: _decode_unpack_indexed_data (modules/gltf/gltf_document.cpp:885)
ERROR: Condition "last_index >= p_source.size()" is true. Returning: ret
   at: _decode_unpack_indexed_data (modules/gltf/gltf_document.cpp:885)
ERROR: FATAL: Index p_index = 0 is out of bounds (size() = 0).
   at: get (./core/templates/cowdata.h:197)

```
