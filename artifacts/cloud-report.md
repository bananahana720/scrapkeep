# Engine error lines in two headless tests

Measurement only: nothing repaired, no game file committed.

- A = ce8eddd7d2. B = the same with ` -- --ball-look=cutaway`. C = 160ed9cd83.
- 10 runs per test per set-up, 4 at a time. A and B alternated; C ran afterwards, on its own.
- All 60 runs exited 0 and ended in PASS (`straight_in_test`: 23 checks).

## Result (`straight_in_test`, runs that had the error)

| error | A | B | C |
|---|---|---|---|
| `Parameter "material" is null` | 10/10 | 10/10 | 0/10 |
| leak errors after the PASS line | 1/10 | 0/10 | 2/10 |

`boss_entrance_continue_test`: no engine error in 30 runs.

`Parameter "material" is null` came once per run, always after the line `[S1 the pilot page's note is said over the radio instead] -> PASS`, with no GDScript backtrace. "Uninitialized RID", `Parameter "m"` and `p_surface` never appeared; 10 runs cannot show that they never happen.

## Read the numbers with this

- The native `horde_stepper` library does not load here (GLIBC 2.43 missing): 3 error lines in every run, and the slower script path ran.
- Import: for A/B the import script stopped on an abort (SIGABRT); for C it finished. One more direct import aborted both times (exit 134). All imported files listed by the `.import` files were present.
- C was checked out with `--no-overlay`, so the 9 files added after 160ed9cd83 were absent too.
- The checkout path is written as `<repo>` in logs and report.
- No lint run, as the job said. No pull request, as CLOUD-WORKER.md says.

## Totals

"Engine errors" leaves out the lines that name horde_stepper (the native library that does not load here).

| set-up | test | runs | runs with engine errors | engine error lines | all error lines | exit codes | seconds (min–max) |
|---|---|---|---|---|---|---|---|
| A | boss_entrance_continue_test | 10 | 0 | 0 | 30 | 0×10 | 76–108 |
| A | straight_in_test | 10 | 10 | 17 | 47 | 0×10 | 76–114 |
| B | boss_entrance_continue_test | 10 | 0 | 0 | 30 | 0×10 | 75–109 |
| B | straight_in_test | 10 | 10 | 10 | 40 | 0×10 | 76–115 |
| C | boss_entrance_continue_test | 10 | 0 | 0 | 30 | 0×10 | 104–113 |
| C | straight_in_test | 10 | 2 | 14 | 44 | 0×10 | 106–112 |

## Error texts

Lines (and runs that had it) per set-up, both tests together.

| id | A | B | C | text |
|---|---|---|---|---|
| E1 | 20 (20) | 20 (20) | 20 (20) | `ERROR: Can't open dynamic library: <repo>/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by <repo>/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).` |
| E2 | 20 (20) | 20 (20) | 20 (20) | `ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.` |
| E3 | 20 (20) | 20 (20) | 20 (20) | `ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.` |
| E4 | 10 (10) | 10 (10) | 0 (0) | `ERROR: Parameter "material" is null.` |
| E5 | 1 (1) | 0 (0) | 2 (2) | `ERROR: Pages in use exist at exit in PagedAllocator: N20RasterizerSceneDummy21GeometryInstanceDummyE` |
| E6 | 1 (1) | 0 (0) | 2 (2) | `ERROR: 8 resources still in use at exit (run with --verbose for details).` |
| E7 | 1 (1) | 0 (0) | 2 (2) | `ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit.` |
| E8 | 1 (1) | 0 (0) | 2 (2) | `ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.` |
| E9 | 1 (1) | 0 (0) | 2 (2) | `ERROR: 2 RID allocations of type 'N13RendererDummy9DummyMeshE' were leaked at exit.` |
| E10 | 1 (1) | 0 (0) | 2 (2) | `ERROR: 3 RID allocations of type 'PN13RendererDummy14TextureStorage12DummyTextureE' were leaked at exit.` |
| E11 | 1 (1) | 0 (0) | 2 (2) | `ERROR: 1 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit.` |

## Every run

| set-up | test | number | exit | seconds | error lines | texts (times) |
|---|---|---|---|---|---|---|
| A | boss_entrance_continue_test | 1 | 0 | 75.8 | 3 | E1 (1), E2 (1), E3 (1) |
| A | boss_entrance_continue_test | 2 | 0 | 83.4 | 3 | E1 (1), E2 (1), E3 (1) |
| A | boss_entrance_continue_test | 3 | 0 | 84.4 | 3 | E1 (1), E2 (1), E3 (1) |
| A | boss_entrance_continue_test | 4 | 0 | 77.5 | 3 | E1 (1), E2 (1), E3 (1) |
| A | boss_entrance_continue_test | 5 | 0 | 85.7 | 3 | E1 (1), E2 (1), E3 (1) |
| A | boss_entrance_continue_test | 6 | 0 | 100.8 | 3 | E1 (1), E2 (1), E3 (1) |
| A | boss_entrance_continue_test | 7 | 0 | 106.5 | 3 | E1 (1), E2 (1), E3 (1) |
| A | boss_entrance_continue_test | 8 | 0 | 105.3 | 3 | E1 (1), E2 (1), E3 (1) |
| A | boss_entrance_continue_test | 9 | 0 | 94.4 | 3 | E1 (1), E2 (1), E3 (1) |
| A | boss_entrance_continue_test | 10 | 0 | 107.8 | 3 | E1 (1), E2 (1), E3 (1) |
| A | straight_in_test | 1 | 0 | 75.7 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| A | straight_in_test | 2 | 0 | 85.7 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| A | straight_in_test | 3 | 0 | 85.5 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| A | straight_in_test | 4 | 0 | 77.5 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| A | straight_in_test | 5 | 0 | 85.9 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| A | straight_in_test | 6 | 0 | 98.7 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| A | straight_in_test | 7 | 0 | 114.4 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| A | straight_in_test | 8 | 0 | 108.2 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| A | straight_in_test | 9 | 0 | 96.4 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| A | straight_in_test | 10 | 0 | 101.2 | 11 | E1 (1), E2 (1), E3 (1), E4 (1), E5 (1), E6 (1), E7 (1), E8 (1), E9 (1), E10 (1), E11 (1) |
| B | boss_entrance_continue_test | 1 | 0 | 75.2 | 3 | E1 (1), E2 (1), E3 (1) |
| B | boss_entrance_continue_test | 2 | 0 | 87.8 | 3 | E1 (1), E2 (1), E3 (1) |
| B | boss_entrance_continue_test | 3 | 0 | 85.2 | 3 | E1 (1), E2 (1), E3 (1) |
| B | boss_entrance_continue_test | 4 | 0 | 77.1 | 3 | E1 (1), E2 (1), E3 (1) |
| B | boss_entrance_continue_test | 5 | 0 | 89.2 | 3 | E1 (1), E2 (1), E3 (1) |
| B | boss_entrance_continue_test | 6 | 0 | 98.0 | 3 | E1 (1), E2 (1), E3 (1) |
| B | boss_entrance_continue_test | 7 | 0 | 108.9 | 3 | E1 (1), E2 (1), E3 (1) |
| B | boss_entrance_continue_test | 8 | 0 | 105.6 | 3 | E1 (1), E2 (1), E3 (1) |
| B | boss_entrance_continue_test | 9 | 0 | 93.0 | 3 | E1 (1), E2 (1), E3 (1) |
| B | boss_entrance_continue_test | 10 | 0 | 108.4 | 3 | E1 (1), E2 (1), E3 (1) |
| B | straight_in_test | 1 | 0 | 75.6 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| B | straight_in_test | 2 | 0 | 85.9 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| B | straight_in_test | 3 | 0 | 86.9 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| B | straight_in_test | 4 | 0 | 77.6 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| B | straight_in_test | 5 | 0 | 91.4 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| B | straight_in_test | 6 | 0 | 101.1 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| B | straight_in_test | 7 | 0 | 114.7 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| B | straight_in_test | 8 | 0 | 107.0 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| B | straight_in_test | 9 | 0 | 96.4 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| B | straight_in_test | 10 | 0 | 107.2 | 4 | E1 (1), E2 (1), E3 (1), E4 (1) |
| C | boss_entrance_continue_test | 1 | 0 | 108.9 | 3 | E1 (1), E2 (1), E3 (1) |
| C | boss_entrance_continue_test | 2 | 0 | 109.3 | 3 | E1 (1), E2 (1), E3 (1) |
| C | boss_entrance_continue_test | 3 | 0 | 107.9 | 3 | E1 (1), E2 (1), E3 (1) |
| C | boss_entrance_continue_test | 4 | 0 | 104.4 | 3 | E1 (1), E2 (1), E3 (1) |
| C | boss_entrance_continue_test | 5 | 0 | 110.9 | 3 | E1 (1), E2 (1), E3 (1) |
| C | boss_entrance_continue_test | 6 | 0 | 112.6 | 3 | E1 (1), E2 (1), E3 (1) |
| C | boss_entrance_continue_test | 7 | 0 | 105.2 | 3 | E1 (1), E2 (1), E3 (1) |
| C | boss_entrance_continue_test | 8 | 0 | 106.8 | 3 | E1 (1), E2 (1), E3 (1) |
| C | boss_entrance_continue_test | 9 | 0 | 112.0 | 3 | E1 (1), E2 (1), E3 (1) |
| C | boss_entrance_continue_test | 10 | 0 | 108.5 | 3 | E1 (1), E2 (1), E3 (1) |
| C | straight_in_test | 1 | 0 | 109.3 | 10 | E1 (1), E2 (1), E3 (1), E5 (1), E6 (1), E7 (1), E8 (1), E9 (1), E10 (1), E11 (1) |
| C | straight_in_test | 2 | 0 | 109.0 | 3 | E1 (1), E2 (1), E3 (1) |
| C | straight_in_test | 3 | 0 | 109.0 | 3 | E1 (1), E2 (1), E3 (1) |
| C | straight_in_test | 4 | 0 | 105.6 | 3 | E1 (1), E2 (1), E3 (1) |
| C | straight_in_test | 5 | 0 | 107.7 | 3 | E1 (1), E2 (1), E3 (1) |
| C | straight_in_test | 6 | 0 | 111.9 | 3 | E1 (1), E2 (1), E3 (1) |
| C | straight_in_test | 7 | 0 | 108.4 | 3 | E1 (1), E2 (1), E3 (1) |
| C | straight_in_test | 8 | 0 | 106.7 | 3 | E1 (1), E2 (1), E3 (1) |
| C | straight_in_test | 9 | 0 | 111.9 | 10 | E1 (1), E2 (1), E3 (1), E5 (1), E6 (1), E7 (1), E8 (1), E9 (1), E10 (1), E11 (1) |
| C | straight_in_test | 10 | 0 | 111.7 | 3 | E1 (1), E2 (1), E3 (1) |

## One full example of each text

### E1: `A-boss_entrance_continue_test-1.log`, line 1

```text
ERROR: Can't open dynamic library: <repo>/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by <repo>/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).
   at: open_dynamic_library (drivers/unix/os_unix.cpp:1066)
```

### E2: `A-boss_entrance_continue_test-1.log`, line 3

```text
ERROR: Can't open dynamic library: <repo>/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by <repo>/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).
   at: open_dynamic_library (drivers/unix/os_unix.cpp:1066)
ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: open_library (core/extension/gdextension.cpp:811)
```

### E3: `A-boss_entrance_continue_test-1.log`, line 5

```text
ERROR: Can't open dynamic library: <repo>/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by <repo>/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).
   at: open_dynamic_library (drivers/unix/os_unix.cpp:1066)
ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: open_library (core/extension/gdextension.cpp:811)
ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: load_extensions (core/extension/gdextension_manager.cpp:333)
```

### E4: `A-straight_in_test-1.log`, line 47

```text
[S5 the gift hangs in the park]  -> PASS
[silent] beat_felt arrived
[silent] fight_over arrived
[silent] floats_joined arrived
[S1 the pilot page's note is said over the radio instead]  -> PASS
ERROR: Parameter "material" is null.
   at: material_get_instance_shader_parameters (servers/rendering/dummy/storage/material_storage.cpp:264)
```

### E5: `A-straight_in_test-10.log`, line 212

```text
[S4 a profile without kits loads]  -> PASS
[S4 and has none]  -> PASS
[S4 a kit saves]  -> PASS
[S4 and comes back]  -> PASS
straight_in_test: PASS (23 checks)
ERROR: Pages in use exist at exit in PagedAllocator: N20RasterizerSceneDummy21GeometryInstanceDummyE
   at: ~PagedAllocator (./core/templates/paged_allocator.h:170)
```

### E6: `A-straight_in_test-10.log`, line 218

```text
   at: ~PagedAllocator (./core/templates/paged_allocator.h:170)
WARNING: Leaked instance dependency: Bug - did not call instance_notify_deleted when freeing.
   at: ~Dependency (servers/rendering/storage/utilities.cpp:56)
WARNING: 17 ObjectDB instances were leaked at exit (run with `--verbose` for details).
   at: cleanup (core/object/object.cpp:2536)
ERROR: 8 resources still in use at exit (run with --verbose for details).
   at: clear (core/io/resource.cpp:822)
```

### E7: `A-straight_in_test-10.log`, line 220

```text
   at: ~Dependency (servers/rendering/storage/utilities.cpp:56)
WARNING: 17 ObjectDB instances were leaked at exit (run with `--verbose` for details).
   at: cleanup (core/object/object.cpp:2536)
ERROR: 8 resources still in use at exit (run with --verbose for details).
   at: clear (core/io/resource.cpp:822)
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit.
```

### E8: `A-straight_in_test-10.log`, line 221

```text
WARNING: 17 ObjectDB instances were leaked at exit (run with `--verbose` for details).
   at: cleanup (core/object/object.cpp:2536)
ERROR: 8 resources still in use at exit (run with --verbose for details).
   at: clear (core/io/resource.cpp:822)
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit.
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.
```

### E9: `A-straight_in_test-10.log`, line 222

```text
   at: cleanup (core/object/object.cpp:2536)
ERROR: 8 resources still in use at exit (run with --verbose for details).
   at: clear (core/io/resource.cpp:822)
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit.
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.
ERROR: 2 RID allocations of type 'N13RendererDummy9DummyMeshE' were leaked at exit.
```

### E10: `A-straight_in_test-10.log`, line 223

```text
ERROR: 8 resources still in use at exit (run with --verbose for details).
   at: clear (core/io/resource.cpp:822)
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit.
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.
ERROR: 2 RID allocations of type 'N13RendererDummy9DummyMeshE' were leaked at exit.
ERROR: 3 RID allocations of type 'PN13RendererDummy14TextureStorage12DummyTextureE' were leaked at exit.
```

### E11: `A-straight_in_test-10.log`, line 224

```text
   at: clear (core/io/resource.cpp:822)
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit.
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.
ERROR: 2 RID allocations of type 'N13RendererDummy9DummyMeshE' were leaked at exit.
ERROR: 3 RID allocations of type 'PN13RendererDummy14TextureStorage12DummyTextureE' were leaked at exit.
ERROR: 1 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit.
```
