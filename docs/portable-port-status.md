# Portable Foxhound / Darner port status

Live audit against `src/rebar` after the portable import wave.

## Already in Rebar (working `REBAR_*` / `switch::` stems)

Most Foxhound stems from the portable backlog land through
`crates/rebar-gpu/src/switch.rs` (`REBAR_{stem}` with `VICTORY_{stem}` fallback),
including texture burst, late looks, upcopy checks, readback region, alpha-to-coverage,
dump-unknown-pipelines, drops-each, replay controls, card-room targets made/after,
residency priority, alias pin, bury aside, snapshot pool, watch bytes, WC bar min,
ask near, priority tiers, drop DXIL, BVH barrier, card steps aside, controls file,
HID beside XInput, stall lanes, and loop trips.

## Added / completed in this wave

| Stem | Notes |
| --- | --- |
| `REBAR_BY_ADDRESS_UNWATCHED` | Opt-in admit of committed unwatched by-address pages (`memory.rs`). |
| `REBAR_WATCH_ALL_RESERVES` | Env gate on title-chosen reserve write-watch (default **on**). |
| `REBAR_BY_ADDRESS_ALIVE` | Alive-byte card budget (default **on**); `=0` uses cumulative total. |
| `REBAR_XMEM_USED=title` | Already worked via `stem_eq`; documented beside `used_is_title`. |
| `cast_probe` example | Ported from Darner into `rebar-gpu/examples/cast_probe.rs`. |
| `rebar-simd` tests | `tests/float.rs` and `tests/memory.rs` from Darner. |

## Intentionally not imported (LOCK / cardpool conflict)

These were classified as portable-with-adaptation in inventory, but completing them
would require twin / pagebuf / gpu_owned / um-pull stacks that Rebar deliberately
keeps out of the cardpool play path.

| Stem / area | Why closed |
| --- | --- |
| `CARD_PULL` | Real donor is VIctory-xmem `pull.rs` and needs BAR-mirror (`um`) plumbing Rebar does not ship. |
| `CBV_ALIGN_HEAP` | Requires `HEAP_TWIN` + `CBV_ALIGN` loader/heap twin path (README: not in Rebar). |
| `LAZY_BACK_EAGER` / `LAZY_BACK_EAGER_MAX` | Requires Darner `gpu_owned/lazy_back` module (LOCK). |
| `WINDOW_READS` | Requires `winreads` + pagebuf/hotpages stack (LOCK under cardpool). |

Setting these names today does nothing by design. Prefer cardpool-safe knobs already listed above.
