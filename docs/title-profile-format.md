# Title profiles

The engine is generic: a translator of console and system interfaces. What it knows of one title (where to patch its executable, which of its shaders play which role for the engine, and data tables) lives in a **title profile**, a file kept outside this repository. The engine reads one at start if one is there; without one, it runs the title as generically as it can, and every feature that needs the profile is off (said once in the log).

This repository holds the engine side only: the reader (`crates/rebar-profile`), the roles it knows, the refusal rules, and tests with a made-up executable. It holds no profile of any real title.

## Where a profile is looked for

In order (`REBAR_TITLE_PROFILE=off` looks nowhere):

1. the folder named by `REBAR_TITLE_PROFILE_DIR`;
2. `%LOCALAPPDATA%\rebar\profiles\<hash>`, where `<hash>` is the BLAKE3 hash of the executable's file in hex: what **Load title profile…** installs, so a profile installed on purpose wins over a stray copy;
3. `%LOCALAPPDATA%\foxhound\profiles\<hash>` (a Foxhound install of the same hash);
4. the folder of the title's executable;
5. the folder of `rebar.exe`;
6. the launcher's folder (`REBAR_LAUNCHER_DIR`, which the launcher passes);
7. one level of folders inside 4 to 6 (an archive unpacked as it is, `install\profile.toml`).

In each folder the engine reads `profile.toml`, then any other `profile*.toml` (a browser's renamed copy such as `profile (1).toml`). Table files are read the same way (`bcpack-tables (1).bin` when the hash matches). The first profile for this executable is used. If there is none, the first profile for another copy is used for its shaders' roles and its tables only; its patch groups and places are not (`exe=differs` on the status line). `REBAR_PROFILE_ANY_EXE=0` refuses that profile whole instead (`other-version`).

The launcher's **Load title profile…** button runs `rebar title-profile install <profile.toml> <executable>`: the chosen profile is checked, then it and its table files are copied into place 2 under the names the profile gives. A `pipelines` table that is missing or does not hash is left out, with a warning; any other table that fails refuses the install and nothing is copied. `rebar title-profile status <executable>` prints one line (`loaded`, `loaded … exe=differs`, `other-version`, `refused`, `not-loaded`), which the launcher shows. `rebar title-profile pipelines <out>` writes the cache record as a `pipelines` table and prints the `[[table]]` stanza to paste into the profile. The shader commands take the executable from `REBAR_TITLE_EXE` (the launcher sets it), else the folder they are given. Warm's child processes are given `REBAR_EXE_BLAKE3` and `REBAR_EXE_STAMP` with that path, and they reuse the hash while the file's size and write time still match.

## The file

`profile.toml`, plain text, with binary tables beside it:

```toml
format = 1

[image]
blake3 = "…64 hex digits…"     # the executable's file

[[patch]]
group = "some_group"            # applied all or nothing
offset = 0x1234                 # in the executable's image, as loaded
stock_len = 8                   # bytes checked from offset (default: as many as `replace` has)
stock_blake3 = "…64 hex…"       # BLAKE3 of those bytes; or stock = "…hex…", the bytes themselves
replace = "b8 {rate:u32} .. 90" # a template: hex bytes, `..` keeps a byte, {value:width} the engine fills in

[[place]]                       # an offset read while running (diagnostics), never written
name = "some_place"
offset = 0x5678                 # or value = 0x48, a number

[[shader]]
role = "bake"                   # what the engine does with it
hash = "0123456789abcdef"       # the engine's 16-hex id of the program
# or, for shaders known by name:
# name_len = 24
# name_fnv = "…16 hex…"         # FNV-1a 64 of the name

# or by the 16-byte digest the shader's container carries:
# digest = "…32 hex…"

[[code_patch]]                  # a patch of a shader's own code before translation
role = "tiled_light_writers"
digest = "…32 hex…"             # or hash = "…16 hex…"
offset = 0x40                   # in the program
expect = "…hex…"                # the bytes there; a shader that differs is left alone
replace = "…hex…"               # as many bytes as `expect`

[[table]]
name = "bcpack"
file = "bcpack-tables.dat"     # beside profile.toml
blake3 = "…64 hex…"

[[table]]
name = "pipelines"              # optional: the pipeline list (see below)
file = "pipelines.bin"
blake3 = "…64 hex…"
```

Unknown keys refuse the file (a misspelling is not silently ignored).

## The pipeline list

A run with `REBAR_PIPELINE_BOOK=1` (play sets it) writes down every pipeline the title creates. `rebar warm` compiles them ahead. Before a first run the record is empty, so each pipeline is compiled when it is first drawn. A profile's `pipelines` table lists them instead: entries as the record in the cache folder has them (a key, the stage and BLAKE3 hash of each shader, and the Direct3D 12 state), without the shader containers.

`rebar warm` adds the listed entries the record lacks before it compiles. It reads each shader they need from the title's own files, found by its hash (the folder of `REBAR_TITLE_EXE`, else the configured game folder), and prints one line: `title profile pipelines: <n> listed, <n> in the record already, <n> added, <n> without their shaders in the game's files`. An entry whose shaders are not all found is not added. `REBAR_PIPELINE_LIST=<file>` names a list file in place of the table.

`rebar title-profile pipelines <out>` writes that list from the record, the pipelines earlier runs drew with first, and prints the `[[table]]` lines that name the file (name, file, blake3). Warm still marks pipelines done by what is in them, under this program's fingerprint, and still retries a pass that ended early.

## Patch templates and the values the engine fills in

A patch's `replace` is a template. Each value is written little-endian, and only the engine fills it in, from its own settings, never from the profile:

| Value | Width | What it is |
|---|---|---|
| `rate` | u32 | the frame rate the program is given (`REBAR_FRAME_INTERVAL_MS`, `REBAR_TITLE_FPS`); 0 for no limit |
| `sim_rate` | u32 | the rate its shortest timer step is made of: `rate`, or 1000 for no limit |
| `output_width`, `output_height` | u32 | the display mode of a native output |
| `scanout_bytes` | u32 | the scanout reservation for that mode (two tiled RGBA8 surfaces, rounded to 2 MiB) |
| `scene_scale` | f32 | the scene's scale of the output |
| `upscaler_mode` | u8 | the FidelityFX quality mode (0 native AA to 4 ultra performance) |
| `upscaler_scale` | f32 | that mode's scale |
| `max_step` | f32 | the longest step the program's timers take, in seconds (`REBAR_MAX_STEP_MS`, 250 ms by default; `off` leaves the title's own 1/15 s cap) |

The engine applies these groups when asked: `native_output` and `scene_scale` for `REBAR_NATIVE_ULTRAWIDE` (3440x1440; `REBAR_NATIVE_WIDE` is the same request and is not an output by itself), `upscaler_path` with them when an upscaler is drawing that picture, `frame_rate` for a frame rate, and `max_step` for the game speed at low frame rates (unless `REBAR_MAX_STEP_MS=off`). Without an upscaler the ultrawide scene scale is 0.7 (2408x1008), inside the 2560x1440 console budget. With an upscaler the output stays 3440 wide and the scene scale is the mode's. Those groups win when they apply. On retail 1.0.2.1 Series X, when they are missing or refused, the same request still writes the 1440p settings cave at 3440x1440 and the temporal scene scale (0.7, or the upscaler's scale), and the host window and swap chain are 3440x1440. The scanout reservation is not a checked retail site, so a title-internal buffer can remain 2560 and that present is scaled into the 3440 chain. A group is applied all or nothing: every site's stock bytes are checked first, and nothing is written if one differs or if the group asks for a value the run has not given. A template value the engine does not know refuses that group (not the profile); a width other than the value's own refuses the profile. Without a profile, or without the group, the program keeps its own output, upscaling and frame rate, and the run says so once, except this retail ultrawide fallback. A mismatched executable (`exe=differs`) keeps the shaders' roles and tables and drops every patch group, including `max_step`; retail ultrawide can still apply when the file is the 1.0.2.1 image.

A group writes every one of its sites each time it is applied, whatever the values. For some values a site's result can equal what the program already holds there, or a site can redirect a load to a literal holding the same value the stock constant holds. The engine does not skip such sites, because a rule that skips sites for particular values would be logic about one program. The program behaves the same, but its image is not byte for byte what code that skipped those writes made. Profiles are checked against such code by behaviour, not by bytes alone, where this applies.

## Roles

A role names what the engine does with a shader, never what the title calls it. Each role's shaders are told in one way only: by the engine's **hash** of the program (the 16 hex digits the frame listings print), by its container's **digest**, or by its **name** (`name_len` and `name_fnv`). A shader told in another way could never be matched; it is left out with a line.

| Role | Told by | The engine… |
|---|---|---|
| `bake` | hash | uploads the textures a bake's pixel shader picks by index before it draws, and makes its pipelines at creation |
| `bake_geometry` | hash | treats it as the geometry stage of a bake (catching pixel shaders the profile does not list) |
| `interface_composite` | hash | takes the picture before the pipeline that holds every shader of the role as the scene without the interface (frame generation) |
| `scene_input` | hash | makes its pipeline at creation, before the first frame needs it |
| `face_shapes` | hash | gives it the blend-shape map made at creation, and makes its pipeline once at its first use |
| `leave_out` | hash | does not run it (`REBAR_LEAVE_OUT` adds hashes; `REBAR_LEAVE_OUT_PROFILE=0` runs the role's shaders) |
| `lds_unbounded` | hash | translates it without the shared-memory bounds checks (`REBAR_LDS_UNBOUNDED=0`: bounded like every other) |
| `rt_resolve` | name | leaves it out of cold pipeline making while ray tracing is skipped |
| `probe_ray_activation` | name | leaves it out of cold pipeline making while probe rays are skipped |
| `ambient.*` | name | uses it for the stand-in for indirect light: `ambient.resolve`, `ambient.radiance`, `ambient.air`, `ambient.miss`, one input each |
| `water.*` | hash | `water.leave_out`: does not run it with `REBAR_WATER_LEAVE_OUT=1` (the launcher's water setting "nopatches"); other `water.` roles are accepted and read by nothing in this version |
| `pass.*` | hash | counts it in the culling census under that number (`pass.0` to `pass.8`) |
| `scene_kernel_64` | digest | gives programs of groups of 64 the wave-wide form on a 32-lane host |
| `wave_wide` | digest | gives programs of groups of 128 the wave-wide form on a 32-lane host |
| `wave_wide_refused` | digest | gives the wave-wide form to programs otherwise refused (`REBAR_WAVE_WIDE_REFUSED`) |
| `meet_lowering` | digest | lets the halves of a two-wave group meet per console wave where not every thread arrives (`REBAR_MEET_LOWERING`) |
| `tile_list_append` | digest | replaces a tile-list program's wave-wide slot allocation with one slot per lane (`REBAR_WATER_TILE_APPEND`) |
| `tile_list_local_plain` | digest | sends that program's tiles with local lights to the plain list (`REBAR_WATER_LOCAL_PLAIN`) |
| `tiled_light_writers` | digest | lets every lane of a tiled light program write where one lane did (`REBAR_WATER_ALL_WRITE`) |
| `shadow_rays` | name | treats the program's rays as shadow rays (`REBAR_SHADOW_RAYS_LIT`) |
| `early_pipeline` | hash | accepted, and read by nothing in this version |
| `cull_census` | hash | accepted, and read by nothing in this version |

Translator roles: `scene_kernel_64`, `wave_wide`, `wave_wide_refused`, `meet_lowering`, `tile_list_append`, `tiled_light_writers`, `tile_list_local_plain`, `shadow_rays`, `lds_unbounded`.

The translator roles and the code patches decide how shaders are translated. The profile's translation key (a digest of those alone, with the format number) is part of the shader cache's key, so a profile that changes a translation translates anew, and one that changes only other roles does not. The run and the shader commands (`rebar shaders`, `rebar warm`) read the same profile in the same way. The run logs the shaders per role it read (`title profile: shaders per role`).

A role the engine does not know is left out with a line, not an error. A `[[code_patch]]` given by hash is read, said, and never applied, because code patches are matched by digest.

## Refusals

- **Another executable:** used for its roles and tables only (see above), or refused whole with `REBAR_PROFILE_ANY_EXE=0`.
- **Another format number:** the whole profile is refused (read before the rest, so a newer format with new keys is said as such).
- **Patch sites that overlap**, in one group or in two: the whole profile is refused.
- **A table file that is not a plain name** beside the profile (a folder, a drive, a stream): the whole profile is refused.
- **A patch group whose stock bytes differ** at any of its sites (or cannot be read): the group is skipped whole; nothing of it is written. Other groups are checked on their own.
- **A table whose file is missing or hashes otherwise:** refused; the feature that needs it is off.
- **A malformed entry:** the whole profile is refused, with the entry named.

Every line says file names and hashes, never title words.

## Making a profile

A profile is made by whoever has the knowledge of a title, from the values that title needs. It is not part of this repository, and none is distributed from here.
