# Dead of Darkness — Native ARM64 PortMaster Port

Native **ARM64 (`aarch64`)** PortMaster port of **Dead of Darkness** (GOG `1.2.0` / GameMaker `2023.8` VM) running via **[GMLoader-Next](https://github.com/JohnnyonFlame/gmloader-next)** on Linux handhelds — developed and verified on **Anbernic RG Vita PRO** (ROCKNIX, RK3576 / Mali-G52, 1920×1080 16:9 OLED).

> **No copyrighted game files or proprietary engine binaries (`libyoyo.so`) are included in this repository or its releases.** You must supply your own legal copy of *Dead of Darkness* (GOG or Steam) and a compatible GameMaker `2023.8–2023.11` ARM64 Android VM `libyoyo.so`.

---

## Verified Performance & Compatibility (RG Vita PRO / ROCKNIX)

| Metric | Verified Result |
|---|---|
| **Display** | Native **1920×1080 (16:9)** fullscreen, crisp pixel art & `EBGaramond` typography |
| **Frame Rate** | Locked **60.0 FPS** (`p50 = 15.6 ms`, `p95 = 20.2 ms`) in menus, cutscenes, and lit gameplay rooms |
| **Shaders** | All **14** in-game GLSL ES shaders verified (`sh_thunder_flash`, `shd_gamma`, `shd_brightness_contrast`, blur, SDF fonts, dynamic room lighting) |
| **Audio** | Native PipeWire stereo output + all **73** `audiogroup*.dat` voice/SFX banks streamed uncompressed (`zip -0`) |
| **Memory & Thermals** | `RssAnon ~810 MiB` (`VmRSS ~1.53 GiB` incl. mmap), **61–67°C** under gameplay |
| **Controls** | Full native gamepad support via `SDL_GAMECONTROLLERCONFIG` (Left Stick movement, D-pad menus/quick-slots, face buttons, shoulders, Pause, Inventory, Map) + `Select + Start` exit |
| **Saves** | Persistent saves & settings stored in `dead-of-darkness/saves/` (`settingsdata.sav`, `savegame1..10.sav`) |

### Aspect Ratio Note (16:9 Only)
*Dead of Darkness* hardcodes a **16:9 (`1280×720` / `1920×1080`)** viewport (`Scale/KeepAspect` enabled, 394/396 rooms set to `1280×720`, 16:9 fullscreen artwork, and hardcoded 1280-wide UI coordinates). On 4:3 handhelds, the game renders letterboxed (`640×360` effective area on 640×480 screens); this port targets **16:9 ARM64 handhelds** such as the RG Vita PRO.

---

## Key Technical Notes

1. **Exact Runtime Pairing Matters:**
   - *Dead of Darkness* (`1.2.0`) is a **GameMaker `2023.8` VM** build (`CODE` chunk present, `BZ2+QOI` textures, `FEDS`/`PSEM`/`PSYS` chunks, `0xFFF5` `pushref` bytecode opcode).
   - `libyoyo.so` **must** be an ARM64 VM runner from **GameMaker `2023.8–2023.11`**:
     - Older runners (`<= 2023.6`) fail on room start with `Unhandled break instruction 0000fff5`.
     - Newer `2024.2+` runners fail on room start with `size mismatch got 142 expected 136`.
   - `build.sh` automatically validates both your `data.win` (VM + GLSL ES shaders) and your `libyoyo.so` before packing.
   - The `gmloadernext.aarch64` build in the release avoids ARMv8.1+ hook `SIGILL` faults on ARMv8.0 SoCs (RK3576 Cortex-A72/A53).
2. **Wayland / Sway Auto-Fullscreen (ROCKNIX):**
   - Cold startup loads ~700 MiB of assets (`game.droid` + `AUDO` + CJK/serif fonts) in ~20–25 seconds, which can outlast ROCKNIX's default `sway_fullscreen` helper timeout.
   - `Dead of Darkness.sh` includes a lightweight Sway IPC watcher that automatically focuses and fullscreens `gmloadernext.aarch64` as soon as its window appears.
3. **Steamworks Extension:**
   - `"disable_extensions": true` in `gmloader.json` cleanly bypasses the desktop `Steamworks 1.5.0` DLL extension on ARM64 Linux.

---

## Controls

| Input | Action |
|---|---|
| **Left Stick** | Move character |
| **D-Pad** | Menu navigation / Quick-equip (Knife, Pistol, Shotgun, Item) |
| **A** *(Confirm)* | Interact / Advance dialogue / Shoot (while aiming) |
| **B** *(Cancel)* | Back / Cancel |
| **X** | Run (hold) / Reload |
| **Y** | Open Inventory (`Inventory / Clues / Map / Files`) |
| **L1** | Inspect |
| **L2** | Aim weapon |
| **R1 / Select** | Quick Map |
| **R2** | Quick-use equipped item |
| **Start** | Pause menu / Skip cutscene prompt |
| **Select + Start** | Quit to EmulationStation (PortMaster hotkey) |

---

## Installation

### Option 1: Build Ready-to-Copy Package on PC (Recommended)

1. Download the open-source ARM64 runtime archive from [Releases](https://github.com/ruslan-k/dead-of-darkness-portmaster/releases) (`Dead-of-Darkness-ARM64-Runtime-v1.0.0.zip`) and extract it to a directory (e.g. `./runtime/`).
2. Provide:
   - Your legal copy of **Dead of Darkness** (GOG `setup_dead_of_darkness_1.2.0_*.exe` installer or extracted Windows/Linux game folder containing `data.win` or `game.unx`, `audiogroup*.dat`, `dod_locale.csv`, `*.ttf`/`*.otf`, `options.ini`, `credits.txt`).
   - A compatible **GameMaker `2023.8–2023.11` ARM64 VM `libyoyo.so`** (or a `.port`/`.apk` archive containing `lib/arm64-v8a/libyoyo.so`).
3. Run `./build.sh`:
   ```bash
   ./build.sh \
     --game ~/Downloads/setup_dead_of_darkness_1.2.0_\(93474\).exe \
     --runtime ./runtime/dead-of-darkness \
     --yoyo /path/to/libyoyo.so
   ```
4. Copy `out/portmaster/Dead of Darkness.sh` and `out/portmaster/dead-of-darkness/` into `/storage/roms/ports/` (or your device's `roms/ports/` folder).

### Option 2: On-Device First-Launch Packing

1. Unzip `Dead-of-Darkness-ARM64-Runtime-v1.0.0.zip` into `roms/ports/`.
2. Copy your GameMaker `2023.8–2023.11` ARM64 VM `libyoyo.so` to `roms/ports/dead-of-darkness/lib/arm64-v8a/libyoyo.so`.
3. Copy your game files (`data.win` or `game.unx`, `audiogroup*.dat`, `dod_locale.csv`, `credits.txt`, `options.ini`, `*.ttf`, `*.otf`) into `roms/ports/dead-of-darkness/gamedata/`.
4. Launch **Dead of Darkness** from Ports — `Dead of Darkness.sh` will automatically pack `game.port` (`zip -0`) on first launch.

---

## Repository Structure

```text
dead-of-darkness-portmaster/
├── build.sh                                # Validates assets & libyoyo.so, packs game.port
├── LICENSE                                 # MIT license for port scripts & configs
├── README.md
└── portmaster/
    ├── Dead of Darkness.sh                 # PortMaster launcher (Wayland/Sway + KMSDRM + on-device packer)
    └── dead-of-darkness/
        ├── gmloader.json                   # GMLoader-Next config (os_windows, extensions disabled)
        ├── port.env                        # Optional per-user overrides
        ├── gamedata/.gitkeep               # Drop folder for on-device packing
        └── license/
            ├── LICENSE.gmloader-next.txt   # GMLoader-Next (GPLv3)
            └── LICENSE.llvm.libc++.txt     # LLVM libc++ (Apache-2.0 with LLVM Exception)
```

---

## Credits & Licenses

- **Dead of Darkness** by Retrofiction Games — please support the developers on [GOG](https://www.gog.com/en/game/dead_of_darkness) or [Steam](https://store.steampowered.com/app/2156490/Dead_of_Darkness/).
- **[GMLoader-Next](https://github.com/JohnnyonFlame/gmloader-next)** by JohnnyOnFlame & PortMaster contributors (GPLv3).
- Port scripts, launcher, and configuration in this repository are released under the **MIT License**.
