# Age of Empires II: DE on Asahi Linux, without a virtual machine

This guide runs the Windows version of Age of Empires II: Definitive Edition directly on a 16K Asahi kernel, through ARM64 Steam and a patched Proton. It contains the ready-made files, the patches behind them, a build script and tests.

**On an ordinary Intel or AMD PC you do not need any of this.** Use normal Steam with GE-Proton. The patches here fix the translation from x86 to ARM and the 16K memory pages, and such a PC has neither.

Unofficial and experimental. It has been tested on **one computer**: an M2 Max with Fedora Asahi Remix 44, kernel 7.3.9 (16K), in December 2026, with game build 26272505.

| | State |
|---|---|
| Start, intro video, menu | Works |
| Ranked benchmark | About 1210, against about 1154 in the `muvm` virtual machine on the same Mac |
| Online lobbies | The list loads and servers answer |
| Multiplayer sync | A recorded 47-minute ranked match replays to the end without a sync error |
| Live multiplayer | Three 4v4 matches (15 to 33 minutes) without a problem. We don't know which systems the other players used |
| The ready-made files | The same program code as the files behind these results, without debug data. Built for generic ARMv8, so an M1 should run them too, but **no M1 has been tried** |
| Xbox sign-in | The menu says "Not signed in" |
| First start without an earlier AoE2 Windows folder | **Not tested yet** |
| Installing the build tools on a clean Fedora | **Not tested yet** |

The Mac also stays noticeably quieter than with the virtual machine.

## Do you need this?

The usual way to play on Asahi is Steam inside `muvm`, a small virtual machine with 4K memory pages. It needs no patches and works with ordinary Proton builds. Use it if you want the simple route.

This guide is for you if you want to avoid the virtual machine, and are fine with things that may break.

## Why an ordinary Proton is not enough

Windows programs expect memory in 4K pages. Asahi uses 16K pages, so four Windows pages share one real page. Three things need a fix:

| Part | Problem on 16K | Fixed by |
|---|---|---|
| Steam | Some of its files cannot be loaded | [steam-asahi-16k](https://github.com/Kobtul/steam-asahi-16k) |
| FEX, which translates x86 code | Misses it when a game changes its own code, and runs the old version | This repository |
| Wine's memory manager | Leaves old data in memory that should be empty | This repository |

The last two are easy to miss, because Proton still starts. In our tests, the original GE-Proton11-19 missed 19,999 of 20,000 code changes.

## Set it up

The commands are for bash.

### 1. Check your system

```bash
uname -m            # aarch64
getconf PAGESIZE    # 16384
```

With `4096` you do not need this guide.

### 2. Make Steam run

Follow [steam-asahi-16k](https://github.com/Kobtul/steam-asahi-16k) until Steam starts natively and you are logged in. **It asks you to make a backup first. Do not skip that.**

### 3. Install the Proton

Close Steam first. Download `aoe2-asahi-16k.tar.xz` from [Releases](https://github.com/Kobtul/aoe2-asahi/releases) into an empty folder, then:

```bash
tar xf aoe2-asahi-16k.tar.xz
aoe2-asahi-16k/install.sh
```

The installer downloads the official GE-Proton11-19 (about 650 MB), checks it, and replaces three files in its own copy. The result goes to `~/.local/share/Steam/compatibilitytools.d/GE-Proton11-19-16K`. An existing Proton is never changed.

The files are made for M1 and newer. They have only been tested on an M2 Max.

### 4. Or build it yourself

Skip this if you used the ready-made files.

```bash
sudo dnf install cmake ninja-build clang flex bison autoconf perl python3 git curl
git clone https://github.com/Kobtul/aoe2-asahi
cd aoe2-asahi
patches/build.sh ~/proton-16k-build
```

This downloads about 1 GB, and took 2 to 8 minutes in total on an M2 Max. It does not touch Steam. At the end it runs the memory tests. Continue only if you see `checks passed`. The line `own_faults=0 (want 1)` is a [known limit](docs/building-proton-16k.md#the-memory-tests), not a failure.

Close Steam, then:

```bash
mkdir -p ~/.local/share/Steam/compatibilitytools.d
cp -a ~/proton-16k-build/GE-Proton11-19-16K ~/.local/share/Steam/compatibilitytools.d/
```

Afterwards you can delete `~/proton-16k-build`.

### 5. Choose it for the game

1. If you have played AoE2 here before, back up its Windows folder. It holds local saves and settings:
   ```bash
   cp -a --reflink=auto ~/.local/share/Steam/steamapps/compatdata/813780 ~/aoe2-backup
   ```
2. Start Steam with the `steam-16k` launcher and install the game.
3. Right-click the game → Properties → Compatibility → "Force the use of a specific Steam Play compatibility tool" → **GE-Proton11-19 (16K)**.
4. Press Play. The first start takes longer.

No launch options are needed. `SKIPINTRO` skips the intro video.

### 6. Check that it really runs natively

While the game runs:

```bash
pgrep '^VM:' || echo "no virtual machine"
grep -ho '/.*libarm64ecfex.dll' /proc/$(pgrep -f '^[A-Z]:.*AoE2DE_s.exe' | head -1)/maps | sort -u
```

The second command should print a path that contains `GE-Proton11-19-16K` or `compatdata/813780`.

## Before you play ranked

AoE2 computes the whole match on every player's computer. If one result differs, the match ends with "Out of sync". So speed must never come at the cost of exact results.

1. **Watch a long recorded match to its end** at the fastest speed. The game compares itself with checksums in the recording, and stops with "Out of sync replaying game" at the first difference.
2. **Play an unranked match** against someone on Windows. A recording does not test the network.

Repeat this after you change the Proton. A game update can also change things.

**Leave these alone:**

- `FEX_TSOENABLED=0` and other FEX speed settings. They relax rules that the game may depend on.
- `ucrtbase.dll`. Older guides replace it with Microsoft's. [Reports](https://github.com/ArkanosisNet/aoe2.arkanosis.net/issues/7) say this has not been needed since 2024, and our replay check passed without it.

## When it does not work

| Problem | Try |
|---|---|
| Steam does not start | `REPAIR.md` in [steam-asahi-16k](https://github.com/Kobtul/steam-asahi-16k) |
| The Proton is not in the list | Restart Steam. Check that the folder is directly inside `compatibilitytools.d` |
| The build stops | Read `fex.log`, `wine.log` and `ge-prep.log` in the build folder |
| The game does not start | Launch options `PROTON_LOG=1 %command%`. The log is `~/steam-813780.log`. It can contain your Steam ID, so check it before you share it |
| AoE2 asks for the ranked performance test again and again | Probably the game itself: [Windows players report it too](https://forums.ageofempires.com/t/aoe-2-de-keep-ask-me-for-performance-test-after-each-game-or-launch/280221). We know no fix |
| Something odd after a while | [Switch the patches off one by one](docs/building-proton-16k.md#another-game-what-to-try) |
| Nothing helps | Play in `muvm` with an ordinary Proton |

## Go back

Choose another Proton under Properties → Compatibility, then:

```bash
rm -r ~/.local/share/Steam/compatibilitytools.d/GE-Proton11-19-16K
```

If the game had a Windows folder before, close Steam, move `steamapps/compatdata/813780` aside and copy `~/aoe2-backup` back in its place.

## Other games

The page fixes are not specific to AoE2, but few other games were tried. The 32-bit fix passes our tests, but no real 32-bit game has been run with it. Some patches were made for the Age of Empires games. [The build guide](docs/building-proton-16k.md) explains every patch, where it comes from and how to switch it off.

## Credits and licenses

- [tarikbc/ageofempires-android](https://github.com/tarikbc/ageofempires-android) (MIT): the FEX patches that make AoE2 fast on ARM. This work builds on them.
- [aurora-steam-native](https://github.com/aurora-silicon/aurora-steam-native) (LGPL-2.1-or-later): faster thread wake-ups in Wine, by AxxzyWasTaken.
- [PS5_MihawkOS](https://github.com/mihawk-99/PS5_MihawkOS) (LGPL-2.1-or-later): the basis of one Wine memory fix.
- [FEX](https://github.com/FEX-Emu/FEX), [Wine](https://www.winehq.org), [Proton](https://github.com/ValveSoftware/Proton) and [GE-Proton](https://github.com/GloriousEggroll/proton-ge-custom).

**AI help:** the 16K patches, the scripts and this guide were written with an AI assistant. FEX and Wine do not accept AI-written code, so please do not submit these patches there. Do not report problems with this build to FEX, Wine, GE-Proton or Valve either, unless they also happen with the original.

The scripts, tests and FEX patches are MIT ([LICENSE](LICENSE), [patches/fex-volpage6/LICENSE](patches/fex-volpage6/LICENSE)). The patches in `patches/wine-16k` and `patches/wine-aurora` are [LGPL-2.1-or-later](patches/COPYING.LGPL-2.1). The repository contains no game or Steam files. Each release contains three built files: Wine's `ntdll.so` (LGPL-2.1-or-later) and two FEX libraries (MIT). Their complete source is this repository's patches plus the exact versions that `patches/build.sh` downloads.
