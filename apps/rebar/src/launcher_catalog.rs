//! Machine-readable catalog for the embedded PowerShell launcher.
//!
//! `rebar launcher-catalog` prints JSON so the UI can sync play defaults, CLI
//! flags, F1 rows, tool commands, and curated expert stems from this build
//! instead of a frozen PowerShell copy.

use serde::Serialize;

const SCHEMA: u32 = 1;

#[derive(Serialize)]
struct Catalog {
    schema: u32,
    play: PlayCatalog,
    kept_env: Vec<&'static str>,
    f1: F1Catalog,
    commands: Vec<CommandEntry>,
    stems: Vec<StemEntry>,
}

#[derive(Serialize)]
struct PlayCatalog {
    args: Vec<PlayArg>,
    defaults: Vec<NameValue>,
}

#[derive(Serialize)]
struct PlayArg {
    long: &'static str,
    kind: &'static str,
    default: Option<&'static str>,
    values: Option<&'static [&'static str]>,
    help: &'static str,
    /// When true the flag is a boolean switch (presence = on).
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    flag: bool,
}

#[derive(Serialize)]
struct NameValue {
    name: &'static str,
    value: &'static str,
}

#[derive(Serialize)]
struct F1Catalog {
    rows: Vec<F1Row>,
    presets: Vec<F1Preset>,
}

#[derive(Serialize)]
struct F1Row {
    key: &'static str,
    label: &'static str,
    page: &'static str,
    values: Vec<F1Value>,
    live: bool,
    in_presets: bool,
    saved: bool,
}

#[derive(Serialize)]
struct F1Value {
    value: &'static str,
    label: &'static str,
}

#[derive(Serialize)]
struct F1Preset {
    name: &'static str,
    rows: Vec<NameValue>,
}

#[derive(Serialize)]
struct CommandEntry {
    name: &'static str,
    about: &'static str,
    args: &'static str,
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    admin: bool,
}

#[derive(Serialize)]
struct StemEntry {
    name: &'static str,
    tier: &'static str,
    blurb: &'static str,
    shape: &'static str,
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    bar_lock: bool,
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    dangerous: bool,
}

/// Print the launcher catalog as JSON on stdout.
pub(crate) fn print() {
    let catalog = Catalog {
        schema: SCHEMA,
        play: PlayCatalog {
            args: play_args(),
            defaults: crate::play::play_defaults()
                .iter()
                .map(|(name, value)| NameValue { name, value })
                .collect(),
        },
        kept_env: crate::play::kept_env().to_vec(),
        f1: f1_catalog(),
        commands: tool_commands(),
        stems: curated_stems(),
    };
    match serde_json::to_string_pretty(&catalog) {
        Ok(json) => println!("{json}"),
        Err(e) => eprintln!("launcher-catalog: {e}"),
    }
}

fn play_args() -> Vec<PlayArg> {
    use rebar_core::i18n::text;
    vec![
        PlayArg {
            long: "series-s",
            kind: "flag",
            default: None,
            values: None,
            help: text("cli.play.series_s"),
            flag: true,
        },
        PlayArg {
            long: "res",
            kind: "enum",
            default: Some("1440"),
            values: Some(crate::play::play_resolutions()),
            help: text("cli.play.res"),
            flag: false,
        },
        PlayArg {
            long: "dlss",
            kind: "enum",
            default: Some("quality"),
            values: Some(crate::play::play_dlss_modes()),
            help: text("cli.play.dlss"),
            flag: false,
        },
        PlayArg {
            long: "framegen",
            kind: "int",
            default: None,
            values: Some(&["2", "3", "4", "5", "6"]),
            help: text("cli.play.framegen"),
            flag: false,
        },
        PlayArg {
            long: "framegen-ready",
            kind: "flag",
            default: None,
            values: None,
            help: text("cli.play.framegen_ready"),
            flag: true,
        },
        PlayArg {
            long: "no-framegen-ready",
            kind: "flag",
            default: Some("true"),
            values: None,
            help: text("cli.play.no_framegen_ready"),
            flag: true,
        },
        PlayArg {
            long: "fg-type",
            kind: "enum",
            default: Some("auto"),
            values: Some(crate::play::play_fg_types()),
            help: text("cli.play.fg_type"),
            flag: false,
        },
        PlayArg {
            long: "reflex",
            kind: "enum",
            default: Some("off"),
            values: Some(crate::play::play_reflex_modes()),
            help: text("cli.play.reflex"),
            flag: false,
        },
        PlayArg {
            long: "fps",
            kind: "int",
            default: Some("60"),
            values: None,
            help: text("cli.play.fps"),
            flag: false,
        },
        PlayArg {
            long: "set",
            kind: "string",
            default: None,
            values: None,
            help: text("cli.play.set"),
            flag: false,
        },
        PlayArg {
            long: "preload",
            kind: "flag",
            default: None,
            values: None,
            help: text("cli.play.preload"),
            flag: true,
        },
    ]
}

fn f1_catalog() -> F1Catalog {
    let rows = rebar_gpu::settings::rows()
        .into_iter()
        .map(|r| F1Row {
            key: r.key,
            label: r.label,
            page: r.page,
            values: r
                .values
                .iter()
                .map(|(value, label)| F1Value { value, label })
                .collect(),
            live: r.live,
            in_presets: r.in_presets,
            saved: r.saved,
        })
        .collect();
    let presets = rebar_gpu::settings::presets()
        .iter()
        .map(|(name, rows)| F1Preset {
            name,
            rows: rows
                .iter()
                .map(|(name, value)| NameValue { name, value })
                .collect(),
        })
        .collect();
    F1Catalog { rows, presets }
}

fn tool_commands() -> Vec<CommandEntry> {
    use rebar_core::i18n::text;
    vec![
        CommandEntry {
            name: "get-dlss",
            about: text("cli.command.get_dlss"),
            args: "",
            admin: false,
        },
        CommandEntry {
            name: "get-fsr",
            about: text("cli.command.get_fsr"),
            args: "",
            admin: false,
        },
        CommandEntry {
            name: "get-d3d12",
            about: text("cli.command.get_d3d12"),
            args: "",
            admin: false,
        },
        CommandEntry {
            name: "get-mfg",
            about: text("cli.command.get_mfg"),
            args: "",
            admin: false,
        },
        CommandEntry {
            name: "nv-profile",
            about: text("cli.command.nv_profile"),
            args: "[--status] [--remove] [--mb 1024|2048] [--exe NAME]",
            admin: true,
        },
        CommandEntry {
            name: "clear-shaders",
            about: text("cli.command.clear_shaders"),
            args: "",
            admin: false,
        },
        CommandEntry {
            name: "caches",
            about: "List or delete shader/pipeline caches.",
            args: "[--delete] [--start-over] [--everything]",
            admin: false,
        },
        CommandEntry {
            name: "warm",
            about: text("cli.command.warm"),
            args: "[--used] [--again] [--jobs N] [--limit N]",
            admin: false,
        },
        CommandEntry {
            name: "preload",
            about: text("cli.command.preload"),
            args: "[PATHS…] [--used|--all] [--jobs N]",
            admin: false,
        },
        CommandEntry {
            name: "shaders",
            about: text("cli.command.shaders"),
            args: "[PATHS…] [--jobs N]",
            admin: false,
        },
        CommandEntry {
            name: "rig",
            about: "Show PC / F1 preset picks; optionally write or apply them.",
            args: "[--home DIR] [--write] [--apply]",
            admin: false,
        },
        CommandEntry {
            name: "pads",
            about: text("cli.command.pads"),
            args: "[--seconds N]",
            admin: false,
        },
        CommandEntry {
            name: "config",
            about: text("cli.command.config"),
            args: "",
            admin: false,
        },
        CommandEntry {
            name: "title-profile",
            about: "Title profile status / install for an executable.",
            args: "status <exe> | install <profile.toml> <exe>",
            admin: false,
        },
        CommandEntry {
            name: "play-defaults",
            about: "Print play SETTINGS as NAME=VALUE lines.",
            args: "",
            admin: false,
        },
        CommandEntry {
            name: "shader-model",
            about: "Print the highest shader model the game card runs.",
            args: "",
            admin: false,
        },
        CommandEntry {
            name: "hardware-rt",
            about: "Print whether the card runs DXR 1.1 / GPU upload heaps.",
            args: "",
            admin: false,
        },
    ]
}

fn curated_stems() -> Vec<StemEntry> {
    vec![
        StemEntry {
            name: "REBAR_CARD_POOLS",
            tier: "memory",
            blurb: "Resizable-BAR card pools (MiB front:back:held). Cemented memory model.",
            shape: "A:B:C",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_HEAP_HOOKS",
            tier: "memory",
            blurb: "Watch title heaps into card pools (pairs with WINDOWS_BAR_*).",
            shape: "0|1",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_POOL_MIRROR",
            tier: "memory",
            blurb: "Pool mirror size in MiB (play raises on Series X).",
            shape: "MiB",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_LAND_IN_PLACE",
            tier: "memory",
            blurb: "Land title memory in place on the card.",
            shape: "0|1|2",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_HEAP_TWIN",
            tier: "lock",
            blurb: "Watched heap twin — fights CARD_POOLS + HEAP_HOOKS. Do not enable under Rebar.",
            shape: "0|1",
            bar_lock: true,
            dangerous: true,
        },
        StemEntry {
            name: "REBAR_PAGE_BUFFERS",
            tier: "lock",
            blurb: "Page-buffer send path — Rebar cardpool is source of truth.",
            shape: "mode",
            bar_lock: true,
            dangerous: true,
        },
        StemEntry {
            name: "REBAR_GPU_OWNED",
            tier: "lock",
            blurb: "Card-owned title memory vs BAR pools.",
            shape: "0|1",
            bar_lock: true,
            dangerous: true,
        },
        StemEntry {
            name: "REBAR_HOT_PAGES",
            tier: "lock",
            blurb: "Darner hot-page residency stack — skip under cardpool.",
            shape: "0|1",
            bar_lock: true,
            dangerous: true,
        },
        StemEntry {
            name: "REBAR_HEAP_SYNC",
            tier: "lock",
            blurb: "Under CARD_POOLS, =1 costs ~250 ms/frame. Keep play default 0.",
            shape: "0|1",
            bar_lock: true,
            dangerous: true,
        },
        StemEntry {
            name: "REBAR_NO_MIRROR",
            tier: "dev",
            blurb: "Opt-in only under cardpool; never a play default.",
            shape: "0|1",
            bar_lock: false,
            dangerous: true,
        },
        StemEntry {
            name: "REBAR_BVH_BUILDER",
            tier: "hwrt",
            blurb: "Xbox BVH builder / ray tracing path (launcher Ray tracing toggle).",
            shape: "0|1",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_HW_RT",
            tier: "hwrt",
            blurb: "Hardware DXR path when the card supports it.",
            shape: "0|1",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_HWRT_FREEZE",
            tier: "hwrt",
            blurb: "Opt-in: freeze BLAS updates (diagnostic).",
            shape: "0|1",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_HWRT_NO_EVICT",
            tier: "hwrt",
            blurb: "Opt-in: refuse BLAS eviction (diagnostic).",
            shape: "0|1",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_HWRT_CARD_DECODE",
            tier: "hwrt",
            blurb: "Opt-in: GPU decode passes for HWRT card path.",
            shape: "0|1",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_AMBIENT",
            tier: "graphics",
            blurb: "Ambient light scale without the title's ray tracing.",
            shape: "float",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_PANEL",
            tier: "graphics",
            blurb: "F3 stats panel.",
            shape: "0|1",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_FULLSCREEN",
            tier: "graphics",
            blurb: "Borderless fullscreen.",
            shape: "0|1",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_ALLOCATOR",
            tier: "dev",
            blurb: "Host allocator: mimalloc (default) or system.",
            shape: "system|mimalloc",
            bar_lock: false,
            dangerous: false,
        },
        StemEntry {
            name: "REBAR_D3D12_DRED",
            tier: "dev",
            blurb: "D3D12 device-removed extended data (advanced logging).",
            shape: "off|light|full",
            bar_lock: false,
            dangerous: false,
        },
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn catalog_serializes_with_play_defaults_and_args() {
        let catalog = Catalog {
            schema: SCHEMA,
            play: PlayCatalog {
                args: play_args(),
                defaults: crate::play::play_defaults()
                    .iter()
                    .map(|(name, value)| NameValue { name, value })
                    .collect(),
            },
            kept_env: crate::play::kept_env().to_vec(),
            f1: f1_catalog(),
            commands: tool_commands(),
            stems: curated_stems(),
        };
        let json = serde_json::to_value(&catalog).expect("json");
        assert_eq!(json["schema"], 1);
        assert!(json["play"]["defaults"].as_array().unwrap().len() > 50);
        assert!(
            json["play"]["args"]
                .as_array()
                .unwrap()
                .iter()
                .any(|a| a["long"] == "dlss")
        );
        assert!(
            json["kept_env"]
                .as_array()
                .unwrap()
                .iter()
                .any(|k| k == "REBAR_HOME")
        );
        assert!(!json["f1"]["rows"].as_array().unwrap().is_empty());
        assert!(
            json["stems"]
                .as_array()
                .unwrap()
                .iter()
                .any(|s| s["bar_lock"] == true)
        );
    }
}
