# cat-steamtxtmode

LD_PRELOAD shim + standalone supervisor for running the Steam client and Team Fortress 2 **headless / textmode** (no visible windows, no OpenGL swaps, reduced graphics/audio overhead), intended for bot setups such as [pastedhook-botpanel](https://github.com/RosneBurgerworks/pastedhook-botpanel) + a cathook fork.

It is a C++ preload library loaded into `steam` / `steamwebhelper` / `tf_linux64` (32-bit and 64-bit variants), plus a small supervisor binary.

## Features

- **Headless X11 / no draws**: hides X11 windows and intercepts GL/Vulkan swap/draw paths so games and Steam render as little as possible.
- **No vsync / no audio**: neutralises vsync and audio calls for low-overhead textmode bots.
- **Synthetic hardware identity**: optionally presents a randomized CPU/GPU/MAC/udev/network fingerprint to the client (hardware profile catalog in `src/steam_fingerprint.cpp`).
- **Steam webhelper trimming**: adds low-end Chromium switches and strips background-throttling switches (`webhelper_args.cpp`).
- **Standalone supervisor** (`catsteamtxtmode`): watches for Steam/TF2 processes and optionally launches configured commands with the shim preloaded.

## Build

Requirements:

- Linux, a C++20/23 compiler (`g++`), `make`
- 32-bit and 64-bit build support: on Arch `gcc-multilib`; on Debian/Ubuntu `g++-multilib`
- The 32-bit toolchain is required because Steam's main client is 32-bit.

```bash
# Build both architectures
make ARCH=32
make ARCH=64

# Run the unit/smoke tests
make ARCH=64 test
```

Outputs:

- `bin/lib64/libcatsteamtxtmode.so` — 32-bit shim
- `bin/libx64/libcatsteamtxtmode.so` — 64-bit shim
- `bin/lib64/catsteamtxtmode`, `bin/libx64/catsteamtxtmode` — standalone supervisor

## Install

Quick install into a Steam tree (this patches `steam.sh` to inject `LD_PRELOAD` when `CAT_STEAM_TXTMODE_PRELOAD` is set, builds both architectures, and installs into `<steam_root>/cat-steamtxtmode`):

```bash
./install.sh /path/to/steam
# or let it auto-detect (/dev/shm/catbot-shared-steam, /opt/catbot-shared-steam, ~/.local/share/Steam, ~/.steam/steam)
./install.sh
```

`steam.sh.patch` shows the equivalent manual patch for older VGUI steam trees. `steamwebhelper.sh` is a wrapper that preloads the 64-bit shim into `steamwebhelper` when `CAT_STEAM_TXTMODE=1`.

## Usage

### With catpanel

Build/install into the shared Steam directory used by the bots, then enable the shim in catpanel's config (`~/.config/catpanel/config.json`):

```json
{
  "steam": {
    "txtmode": {
      "enabled": true,
      "hide_windows": true,
      "drop_draws": true,
      "frame_interval_us": 8000,
      "library": null,
      "library64": "/path/to/steam/cat-steamtxtmode/libx64/libcatsteamtxtmode.so"
    },
    "webhelper": {
      "trim": true,
      "single": false,
      "nosandbox": true,
      "cleanup": true,
      "cleanup_seconds": 10
    }
  }
}
```

`library` / `library64` can be left `null` if the shim is built into the default locations expected by catpanel. Do **not** enable `webhelper.single` (`--single-process`): in testing it prevented Steam from logging in.

### Standalone supervisor

```bash
bin/libx64/catsteamtxtmode --config catsteamtxtmode.cfg
```

See `catsteamtxtmode.cfg.example` for every option. `launch_missing=1` with `steam_command` / `tf2_command` lets it launch processes itself; commands are executed directly without a shell.

## Environment variables

The shim reads its settings from the environment (catpanel sets these automatically):

| Variable | Default | Meaning |
|---|---|---|
| `CAT_STEAM_TXTMODE` | `1` | Master switch (`0` disables the shim) |
| `CAT_STM_DISABLE` | `0` | Force-disable the shim |
| `CAT_STEAM_TXTMODE_HIDE_WINDOWS` / `CAT_STM_HIDE_X11` | `1` | Hide X11 windows |
| `CAT_STEAM_TXTMODE_DROP_DRAWS` / `CAT_STM_NO_GL` | `1` | Suppress GL draws/swaps |
| `CAT_STM_NO_VSYNC` | `1` | Disable vsync |
| `CAT_STM_NO_AUDIO` | `1` | Disable audio |
| `CAT_STEAM_TXTMODE_FRAME_INTERVAL_US` / `CAT_STM_FRAME_CAP_US` | `8000` | Frame cap interval (µs) |
| `CAT_STEAM_TXTMODE_TRIM_WEBHELPER` / `CAT_STM_WEBHELPER_TRIM` | `0` (standalone) / `1` (catpanel) | Add low-end Chromium switches |
| `CAT_STM_WEBHELPER_SINGLE` | `0` | Add `--single-process` (known to break login; leave off) |
| `CAT_STM_WEBHELPER_NOSANDBOX` | `1` | Add `--no-sandbox` |
| `CAT_STEAM_TXTMODE_SYNTHETIC_HARDWARE` / `CAT_STM_SYNTHETIC_HARDWARE` | from config | Randomize synthetic hardware identity |
| `CAT_STEAM_TXTMODE_HARDWARE_SEED` / `CAT_STM_HARDWARE_SEED` | random | Deterministic hardware-profile seed |
| `CAT_STEAM_TXTMODE_PRELOAD` | — | Colon-separated preload list read by the patched `steam.sh` |
| `CAT_STEAM_TXTMODE_LIBRARY64` | — | 64-bit shim path used by `steamwebhelper.sh` |

`CAT_STM_LOG=0` silences the shim's stderr logging.

## Files

- `src/cat_steamtxtmode.cpp` — X11/GL/Vulkan/audio/textmode interception
- `src/steam_fingerprint.cpp`, `steam_fingerprint_exports.cpp` — synthetic hardware identity
- `src/webhelper_args.cpp` — `steamwebhelper` argv rewriting
- `src/cat_steamtxtmode_standalone.cpp` — standalone supervisor
- `tests/` — synthetic-fingerprint and client-load tests
- `install.sh`, `Makefile`, `steam.sh.patch`, `steamwebhelper.sh`

## Notes

- This modifies how the proprietary Steam client runs (via `LD_PRELOAD` and a `steam.sh` patch). Use it only with accounts and systems you are allowed to use this way; modifying the Steam client may violate Valve's terms of service. Not affiliated with or endorsed by Valve.
- The synthetic hardware feature exists to present consistent randomized hardware info to the client. Use responsibly.
- No account credentials, webhook URLs, API keys, or machine-specific data are stored in this repository.

## License

GPL-3.0-or-later — see `LICENSE`.
