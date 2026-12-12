# Plan: Build a Linux System with Debian Packages, Following LFS Methodology

**Goal:** Build a minimal, self-owned Linux system on this machine using Debian binary packages (`.deb` via `apt`/`dpkg`) instead of compiling everything from source, while keeping the *discipline* of Linux From Scratch (LFS): an isolated, minimal, fully-understood base; a clean host/target separation; a chroot-based build; and a documented, reproducible process.

**Working assumptions (adjust if needed):**
- Host is Debian/Ubuntu (packages already available).
- Target is a minimal server-ish base; desktop packages are additive later.
- First build in a VM or a loop-mounted disk image; bare metal only once the process is proven.

---

## 0. What changes vs. real LFS (read this first)

| LFS concept | Debian-package equivalent |
|---|---|
| Build toolchain from source (binutils, gcc, glibc) in chroot | Skip it — `debootstrap` installs a prebuilt, signed toolchain from packages. This is the one big substitution. |
| Verify downloads (md5/sha256 + signatures) | `apt` verifies package hashes + repo signing keys automatically; keep repo keys pinned. |
| `/tools` partition + one-shot toolchain tests | Not needed; keep LFS's *spirit* with sanity tests inside the chroot instead. |
| Manual SysV bootscripts | Debian `systemd` units (default) or SysV scripts if you want the LFS-style manual init. |
| Compile custom kernel | Either install `linux-image-*` package (fast) or still build your own kernel from source (LFS-faithful). |

**Core idea:** LFS teaches you *every file in the system*. With Debian packages you trade source-level control for package-level control: you still decide exactly which packages enter the system, in which order, and you verify them — you just don't compile them.

---

## Phase 1 — Host preparation (LFS ch. 1–5 analog)

1. **Host requirements check:** Debian-based host, ~2 GB free RAM for the chroot work, ~10 GB target disk (can be a file), working `apt`, root access.
2. **Create a non-root build user** (LFS practice — never build as root on the host):
   ```bash
   sudo adduser lfs
   sudo usermod -aG sudo lfs   # or use root for the few mount/chroot steps
   ```
3. **Set environment** (LFS-style):
   ```bash
   export LFS=/mnt/lfs          # or wherever the target root lives
   export LC_ALL=POSIX
   umask 022
   ```
4. **Choose the target medium** (decision point):
   - **Recommended for first build:** a VM (QEMU/VirtualBox) or a loop image:
     ```bash
     truncate -s 20G $LFS.img
     sudo losetup -f --show $LFS.img
     sudo mkfs.ext4 /dev/loop0
     sudo mount /dev/loop0 $LFS
     ```
   - Or a real spare disk partitioned: `/boot`, `/`, `swap` (LFS ch. 2 layout).
5. **Create mountpoints** inside `$LFS`: `/dev`, `/proc`, `/sys`, `/run`, `/boot`, plus standard dirs (`bin`, `sbin`, `usr`, `var`, `tmp`, `etc` — debootstrap creates most).

---

## Phase 2 — Bootstrap the base system (LFS ch. 6–7 analog: "the toolchain")

This replaces LFS's entire source toolchain build with one command that downloads and verifies signed base packages:

```bash
sudo debootstrap --arch=amd64 bookworm $LFS http://deb.debian.org/debian
```

- Use `mmdebstrap` instead if you prefer apt inside the bootstrap (faster, more suites).
- Result: a minimal, bootable-ish root containing `dpkg`, `dash`, `coreutils`, `grep`, `sed`, `tar`, `gcc`/`libstdc++`, `libc`, `util-linux`, `login`, `init` bits, etc. **Nothing else** — that is the LFS minimalism you keep.
- Pin the Debian suite (bookworm/trixie) in your build log so the build is reproducible.
- **Keep the LFS "verify" habit:** after bootstrap, enter the chroot and run sanity checks:
  ```bash
  sudo chroot $LFS /bin/sh -c 'ldd --version; gcc --version; echo "int main(){return 0;}" > /tmp/t.c && gcc /tmp/t.c -o /tmp/t && /tmp/t && echo SANITY-OK'
  ```

---

## Phase 3 — Chroot and configure the target system (LFS ch. 8 analog)

```bash
sudo mount --bind /dev  $LFS/dev
sudo mount --bind /proc $LFS/proc
sudo mount --bind /sys  $LFS/sys
sudo mount --bind /run  $LFS/run
sudo cp /etc/resolv.conf $LFS/etc/resolv.conf
sudo chroot $LFS /bin/bash
```

Inside the chroot, mirror LFS ch. 8's "Adjusting the Toolchain / Creating Files" checklist, but via packages/config:

1. **Package manager inside the target:** configure `/etc/apt/sources.list` (only the suites you want) and `apt update`.
2. **Identity & network:** hostname, `/etc/hosts`, static or DHCP config.
3. **Locales & timezone:** `dpkg-reconfigure locales`, `ln -sf /usr/share/zoneinfo/... /etc/localtime` (LFS: `tzdata` package does this).
4. **Filesystem table:** write `/etc/fstab` for your real disk layout (LFS ch. 2 revisited).
5. **Users:** set root password, create your user (`adduser`).
6. **Init system decision (decision point):**
   - systemd (Debian default): install `systemd`, `systemd-sysv`, enable `sshd` etc. — pragmatic.
   - SysV (LFS-faithful): keep `sysvinit-core` from the bootstrap set and hand-write your bootscripts like LFS ch. 10–11. Educational, more work.
7. **Essential packages** (LFS "Essential" list, package versions): `initramfs-tools` or `dracut`, `kmod`, `grub`, `linux-image-amd64` (see Phase 4), `openssh-server`, `man`, `man-db`, `vim`/`nano`, `rsync`, `less`, `sudo`.

---

## Phase 4 — Kernel & bootloader (LFS ch. 9–10 analog)

**Option A — Debian kernel package (recommended first time):**
```bash
apt install linux-image-amd64 linux-headers-amd64
```
Still a real kernel you chose, configured via Debian's sane defaults; you can always recompile later.

**Option B — LFS-faithful custom kernel (do this once you own the system):**
- Fetch kernel source, configure like LFS ch. 9 (make menuconfig: drivers for *your* disk/ NIC, ext4, etc.).
- Build, install modules (`make modules_install`), copy `bzImage` to `/boot`, then install GRUB manually per LFS ch. 10 (`grub-install`, write `grub.cfg` by hand or via `update-grub`).

**Bootloader:** install `grub-pc` (or `grub-efi-amd64` for UEFI), install to the target disk, generate config, **do not reboot into the host's bootloader**.

---

## Script layout (numbered sequence + main.sh orchestrator)

| Script | Phase | What it does |
|---|---|---|
| `main.sh` | — | Entry point: exports shared config, runs steps in order; skips already-OK steps (resume), `--keep-going` continues past failures, `--force` re-runs all, or a single step (`sudo bash main.sh 0500`) |
| `0100-prepare-host.sh` | 1 | Tool checks, build user, `$LFS`/`output` dirs |
| `0200-debootstrap.sh` | 2 | `debootstrap` minimal base (idempotent skip if `$LFS` populated) |
| `0300-chroot-config.sh` | 3 | Bind mounts, `root-setup.sh` written + run in chroot |
| `0400-sanity-check.sh` | 4 | Hello-world compile/run inside the target |
| `0450-install-chrome.sh` | 4.5 | Installs Google Chrome from China mirrors (TUNA/debiancn pool → wget + dpkg; `dl.google.com` unreachable in mainland) |
| `0500-pack-iso.sh` | 5 | `mksquashfs` (xz) → ISO staging → `grub-mkrescue` |
| `0600-manifest.sh` | 6 | `dpkg-query` manifest, unmount |
| `install.sh` | runtime | Ships inside the ISO; installs the system to disk from the live session |
| `mirrors.txt` | data | List of mainland-China Debian mirrors (Aliyun, Tencent, Huawei, 163, universities…) |
| `packages.txt` | data | LFS Essential + BLFS desktop package list (`# 分组名` groups; `(recommends)` marker for full desktop installs; `$ARCH` auto-expanded) |
| `pkg-install.sh` | runtime | Ships into the chroot; installs `packages.txt` group by group |
| `0700-test-mirrors.sh` | utility | Speed-tests `mirrors.txt`, writes the fastest to `output/fastest-mirror.txt` |

Numbering uses a **100 interval** so new scripts can be slotted in between (e.g. `0250-foo.sh` runs after `0200` and before `0300`; just add it to `main.sh`'s `STEPS` array in the right position).

**Logging & resume:** each step's output is captured to `output/logs/<step>.log`, and `output/logs/status.tsv` records OK/FAIL per step. `main.sh` skips steps already OK (resume without redoing), stops on the first failure unless `--keep-going`, and `--force` re-runs everything. Each step script is re-runnable — idempotent guards (mountpoint checks, user-exists checks, debootstrap marker) plus a per-step self-check, so retrying a failed step is safe.

**Mirror workflow** (run before building — downloads dominate build time):

```bash
bash 0700-test-mirrors.sh        # tests Packages.gz download speed, parallel
MIRROR="$(cat output/fastest-mirror.txt)" sudo bash main.sh
```

`main.sh` defaults to `deb.debian.org`; set `MIRROR` (or edit its default) to the tested winner. `SUITE`/`ARCH` of the test file must match the build.

**Package scope:** the list follows LFS + BLFS. `packages.txt` includes the full LFS Essential set (binutils, gcc, make, bison, gawk, texinfo, … — everything from the LFS book's essential list in package form), plus BLFS desktop groups: **GNOME** and **LibreOffice** (with recommends, via the `(recommends)` group marker), and an optional **Chrome** install — since Chrome is not in Debian and `dl.google.com` is unreachable from mainland China, `0450-install-chrome.sh` downloads the official deb from a China mirror pool (TUNA's Armbian pool, debiancn as fallback) and installs it with `dpkg` inside the chroot; `chromium` (Debian repo) is the commented fallback.

**Size & RAM implications of the BLFS scope:**
- Installed size grows to roughly 2.5–3.5 GB (GNOME ≈ 1.5 GB, LibreOffice ≈ 0.5 GB, plus deps) → squashfs (xz) ≈ 1.3–1.8 GB → ISO ≈ 1.5–2 GB.
- Live boot needs RAM for the squashfs + tmpfs overlay: use `-m 4096` or more in QEMU (`-m 2048` will struggle). Installing straight to disk from the live session avoids the RAM peak.
- Build time: several more minutes of downloads + dpkg unpacking; the mksquashfs xz pass takes longer on the bigger tree.

---

## Phase 5 — Package as installable ISO (squashfs-compressed)

1. **Compress the chroot** with `mksquashfs` (xz), excluding pseudo filesystems:
   ```bash
   mksquashfs $LFS live/filesystem.squashfs -comp xz -e dev -e proc -e sys -e run
   ```
2. **Stage the ISO tree**: `live/vmlinuz`, `live/initrd.img`, `live/filesystem.squashfs`, `boot/grub/grub.cfg` (live menu), plus an `install.sh` for the live session.
3. **Build the ISO**: `grub-mkrescue` (isohybrid — boots from CD, USB, or disk).
4. **First boot test**: run the ISO in QEMU; the live session boots the squashfs as rootfs.
5. **Install to disk** from the live session: `sh /cdrom/install.sh` — partitions, formats, unsquashfs, GRUB, fstab (see `install.sh`).
6. **Snapshot / manifest** as the golden build.

---

## Phase 6 — Documentation, manifest, hardening (LFS ch. 11 + "Package Management" analog)

- **Manifest:** `dpkg -l` inside the target → save as `installed-packages.txt`. LFS philosophy: *you know every piece of your system* — the manifest is your LFS book substitute.
- **Reproducibility:** script Phases 1–3 into a single `build.sh`; log suite versions; rebuild in a fresh VM to prove it works.
- **Cleanup:** remove `debootstrap` leftovers, `apt clean`, drop build-only packages.
- **Security posture:** apt signature checking stays on; document how you'd update (`apt update && apt upgrade`) — the packages are signed, so this is your LFS "verify integrity" guarantee.
- **Extend deliberately:** add packages one category at a time (web server, container runtime, desktop…), keeping the system understandable.

---

## Risks & notes

- `debootstrap` *is* essentially Debian's answer to LFS — you're following an established path, which is good.
- Don't mix suites inside the target (bookworm base + trixie packages = breakage). Keep one suite until you deliberately upgrade.
- If building bare metal, **do not** install GRUB onto the host disk by accident — triple-check the target device.
- First build in a VM; snapshot before each risky step.
- `chroot` needs bind mounts for `/dev`, `/proc`, `/sys`, `/run` or things like `apt`/`grub-install` misbehave.

---

## Decision points (tell me your answers and I'll tailor the plan)

1. **Medium:** VM image vs. real partition(s) vs. bare-metal spare disk?
2. **Init:** systemd (pragmatic) or SysV scripts (LFS-faithful)?
3. **Kernel:** Debian package first, or custom-built from day one?
4. **Base suite:** Debian stable (bookworm/trixie)? Anything else (Ubuntu base, etc.)?
5. **Goal:** server, desktop, or learning/kits?
