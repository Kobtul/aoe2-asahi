# Building the 16K Proton

`GE-Proton11-19-16K` is GE-Proton11-19 for ARM64 with three files replaced:

| File | Job | Changed because |
|---|---|---|
| `ntdll.so` | Wine's memory manager and thread wake-ups | 16K memory fixes, faster wake-ups |
| `libarm64ecfex.dll` | FEX, translates 64-bit x86 code | 16K memory fixes, AoE2 speed and compatibility patches |
| `libwow64fex.dll` | FEX, translates 32-bit x86 code | Same source, 32-bit build |

Everything else (DXVK, VKD3D, the Proton script, the other Wine files) is GE's original build.

## Why 16K needs patches

Windows programs expect memory in 4 KB pages. This kernel uses 16 KB pages, so four Windows pages share one real page, and protection can only be set for all four together. Two things break in the original files:

- **Changed code goes unnoticed.** FEX write-protects translated code, so that a write to it causes a fault and FEX translates again. Without 16K support it keeps running the old translation. Games with copy protection, .NET or Mono change code all the time.
- **Freed memory keeps old data.** Windows promises zeroes when a page is released and used again. Wine could not release a quarter of a real page and left the old contents.

Our tests show both on the original GE build: 19,999 of 20,000 code changes missed, and 200 of 200 reused pages not zeroed.

## Rebuild

```bash
sudo dnf install cmake ninja-build clang flex bison autoconf perl python3 git curl
patches/build.sh ~/proton-16k-build
```

The script downloads the pinned sources, checks the two archives, applies the patches, builds the three files, assembles the Proton and runs the memory tests. It never touches Steam. It ends with `checks passed` and the path of the result. If it stops, read `fex.log`, `wine.log` and `ge-prep.log` in that directory.

**Reproducible in what matters, not byte for byte.** Two builds on the same Mac had the same instructions in `ntdll.so`, and FEX files that differ in 14 bytes. Folder names and timestamps are stored in the files, so checksums differ. FEX is built for Apple M1 and newer (`TUNE_CPU` in `build.sh`).

## Sources

| What | Version | Origin |
|---|---|---|
| Proton | `GE-Proton11-19`, commit `ba902ccae8f8a56cce149154490078c8f0b780be` | [GloriousEggroll/proton-ge-custom](https://github.com/GloriousEggroll/proton-ge-custom), ready-made ARM64 archive plus its source |
| Wine | `7f082c6bc0fefc57c20b6081f65046a22ee8441e` | [ValveSoftware/wine](https://github.com/ValveSoftware/wine), as pinned by GE |
| wine-staging | `6cc805ea57132eeaf44764e9213823c9b8d0d300` | [wine-staging](https://github.com/wine-staging/wine-staging), as pinned by GE |
| FEX | `7d3090f78237267b2adf2d32116f0105b8d665cb` | [FEX-Emu/FEX](https://github.com/FEX-Emu/FEX) |
| Compiler | llvm-mingw 20261215 | [mstorsjo/llvm-mingw](https://github.com/mstorsjo/llvm-mingw) |

GE's own patches come with its source. The build script runs only the Wine part of GE's `protonprep-valve-staging.sh`, selected by line number, so those numbers are valid only for this GE version.

## Every patch

### FEX: `patches/fex-volpage6/`

From [tarikbc/ageofempires-android](https://github.com/tarikbc/ageofempires-android), commit `3b4d1472107813c378d973b3668b0b95e349e73a`, folder `patches/fex` (0020 from its `runtime` subfolder). MIT license, kept beside the patches. This set is what we call "volpage6". It was made to run the Age of Empires games on Android.

"Off switch" is an environment variable. In Steam's launch options: `FEX_EXP_VOLPAGE=0 %command%`.

| Patch | What it does | Mainly for | Off switch |
|---|---|---|---|
| 0004 | Tells the game its own page protection, not the one FEX set secretly | Copy protection that inspects memory | none |
| 0006 | Direct system calls return the registers as real hardware does | Copy protection | none |
| 0007 | Rewrites the start of some exported functions so a hook check accepts them | Copy protection | none |
| 0009 | Experiment that skips a cleanup step. Off by default, unsafe in general; leave it off | Speed | already off (`FEX_EXP_SKIP_CALLRET_RESET=1` turns it on) |
| 0010 | Faster return to x64 code after an exception | Speed | `FEX_EXP_FASTCONTINUE=0` |
| 0012 | Stops trapping memory regions whose code changes constantly and checks the contents instead | Speed with self-changing code | `FEX_EXP_VOLATILE=0` |
| 0013 | Translated-code buffer 512 MB instead of 128 MB, so it is flushed less often | Large games; uses more memory | none |
| 0014 | Reuses a translation when the same code comes back | Speed with self-changing code | `FEX_EXP_REUSE=0` |
| 0015 | Fixes a wrong-size memory read. Merged in FEX itself on 2026-10-12 (`94ff2b0c6`) | Everything | none |
| 0016 | Remembers CPU clock information for 250 ms | AoE2 asks about 45 times per second | none |
| 0017 | Raises some game exceptions without a slow detour through Linux | Copy protection that raises thousands per second | `FEX_EXP_FASTTRAP=0`, `FEX_EXP_FASTRAISE=0` |
| 0020 | Extends 0012 to single pages | Speed with self-changing code | `FEX_EXP_VOLPAGE=0`, `FEX_EXP_VOLRIP=0` |

The numbers missing from the list are the author's diagnostic or abandoned patches. We do not use them.

### FEX: `patches/fex-16k/volpage6-16k.patch`

Ours, written with AI help. Applies after the twelve above and only fits on top of them.

- Traps writes on whole 16K pages, and forgets translations for the whole 16K page.
- Where code shares a real page with writable data, trapping is not possible. It compares the code's contents before running it instead.
- Fixes a deadlock that this content check exposed.
- Sizes FEX's own guard pages for 16K.
- Rejects saved translations on pages that cannot be trapped.

[mihsian77/FEX#1](https://github.com/mihsian77/FEX/pull/1) solves the first point in a similar way for Android, and was merged there on 2026-12-25.

### Wine: `patches/wine-16k/ge-11-19-ntdll-16k.patch`

| Part | Origin |
|---|---|
| Resets page protection when memory is released | Wine commit `17e0faedd9`, brought back to GE's older Wine |
| Zeroes the released part of a shared 16K page | Adapted from [mihawk-99/PS5_MihawkOS](https://github.com/mihawk-99/PS5_MihawkOS), `wine/patches/0936-ntdll-zero-partial-host-pages-on-decommit.patch`, LGPL-2.1-or-later |
| Aligns the Steam client redirect to real pages | Ours, written with AI help |

### Wine: `patches/wine-aurora/`

From [aurora-silicon/aurora-steam-native](https://github.com/aurora-silicon/aurora-steam-native), commit `c91bd3652a63bf936c6540a494b672b7dd92258c`, folder `proton`. Author AxxzyWasTaken, LGPL-2.1-or-later. They are for speed, not for 16K, and useful to every game. Apply in this order:

| Patch | What it does | Off switch |
|---|---|---|
| `slim-syscall-dispatcher` | Saves fewer registers on each Windows system call | none |
| `alert-futex` | Wakes a thread through Linux only when it really sleeps | none |
| `alert-adaptive-spin` | Waits actively for a moment before sleeping when wake-ups come quickly | `WINE_ALERT_SPIN_US=0` |

In a small test, waking a thread went from 20.2 to 2.4 microseconds. The AoE2 score went from 1198.6 to about 1210.7.

### Tried or skipped

| Patch (Aurora) | Result |
|---|---|
| `el0-qpc` | Built and tested: 1196.8, no gain |
| `futex-queue-fast-wake`, `yield-spin-backoff` | Not tried; the profile showed little to win |
| `virtual-query-seqlock`, `unwind-seqlock-cache` | Do not apply cleanly to GE's Wine |

## The memory tests

```bash
tests/16k/run.sh PROTON_DIR LLVM_MINGW_BIN_DIR
```

- `pages.c`: changes code and memory in several layouts, as 64-bit and 32-bit program. Every `bad` and `stale_code` must be 0.
- `tso.c`: checks that memory order between threads is as on Intel/AMD. `bad` must be 0.

`own_faults=0 (want 1)` is a **known limit**, not a failure: a read-only 4K page beside a writable one cannot be protected on 16K. A game that depends on that fault will not work natively. Use `muvm` for it.

## Another game: what to try

Usually no new build is needed. Go in this order and change one thing at a time:

1. **Does it work in `muvm` with an ordinary Proton?** If not, the 16K setup is not the cause. Check ProtonDB.
2. **Black screen at the start?** Often the intro video. Look for a "skip intro" option.
3. **Get a log:** launch options `PROTON_LOG=1 %command%`, log in `~/steam-<number>.log`.
4. **Rule out the AoE2-specific patches:**
   ```
   FEX_EXP_VOLATILE=0 FEX_EXP_VOLPAGE=0 FEX_EXP_VOLRIP=0 FEX_EXP_REUSE=0 FEX_EXP_FASTCONTINUE=0 FEX_EXP_FASTTRAP=0 FEX_EXP_FASTRAISE=0 %command%
   ```
   If that helps, remove them one by one to find the culprit. The patch author did not test every switch.
5. **Rule out the wake-up patch:** `WINE_ALERT_SPIN_US=0 %command%`.
6. **Suspect a patch without a switch (0004, 0006, 0007, 0013, 0016)?** This needs a build without it. Our 16K patch expects all twelve, so it may need adjusting.

If a game needs its own build, keep the first one intact: change `NAME` in `patches/build.sh` and `install.sh`, for example to `GE-Proton11-19-16K-mygame`, and select that Proton only for that game. After replacing the Proton that you use for AoE2, repeat the sync check.

## Installing a build

The name must be new, otherwise you overwrite the working one. Close Steam, then:

```bash
cp -a ~/proton-16k-build/NAME ~/.local/share/Steam/compatibilitytools.d/
```

Start Steam and choose it under the game's Properties → Compatibility. To remove it, first choose another Proton for the game, then delete that folder.

## Moving to a newer version

- **GE-Proton:** change `GE`, `NAME` and the archive checksum in `patches/build.sh` and `install.sh`. Find the Wine part in the new `protonprep-valve-staging.sh` and update the line numbers. Rename the Wine 16K patch, and drop parts that the newer Wine already has. Plain Wine 12.0-rc3 still fails the release-memory test, so keep that part. (The [lacamar/wine-arm64ec](https://github.com/lacamar/wine-arm64ec-rpm) package of rc3 passes, because it has its own patch for it.)
- **FEX:** change the commit. First look for a newer set in tarikbc's repository, because twelve patches have to fit. 0015 is already included in newer FEX.
- **Afterwards:** the memory tests, then the game, and for AoE2 the [sync check](../README.md#before-you-play-ranked) before any multiplayer.

## Sharing it

- FEX and Wine do not accept AI-written code, so the 16K patches cannot be submitted there.
- If you share built files, you must also offer the matching source, because the Wine part is LGPL.
