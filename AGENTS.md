# Agent Notes

This repo is a minimal Zig x86_64 freestanding kernel that boots via Limine v10.
The goal is "it boots" (no terminal output, no framebuffer drawing).

## Environment

- Zig: `0.16.0-dev.2637+6a9510c0e`
- Bootloader: Limine v10 (binary branch)

## Layout

- `src/kernel.zig`: minimal `kmain` which halts; Limine base revision tag + request markers.
- `src/x86_64.ld`: linker script placing the kernel in the upper half (`0xffffffff80000000`).
- `src/limine.conf`: Limine menu entry.
- `build.zig`: builds kernel, builds Limine host tool from `limine.c`, makes ISO with `xorriso`, runs `limine bios-install`, runs QEMU.

## Dependencies

Vendored under `deps/` via `git subtree` (see `build.zig.zon`):

- Limine binaries + `limine.c`:
  - `deps/limine` (tracks `https://codeberg.org/Limine/Limine.git` ref `v10.x-binary`)
- Limine protocol header:
  - `deps/limine-protocol` (tracks `https://codeberg.org/Limine/limine-protocol.git` ref `trunk`)

To update the vendored deps:

- `./scripts/sync-subtrees.sh`

Note: Limine moved to Codeberg; cloning is reliable. Fetching "raw" files over HTTP may return anti-scraper HTML.

## Known Pitfalls / Learned Lessons

- Limine x86_64 constraint: the kernel ELF must not have lower-half `PT_LOAD` segments.
  - Symptom: Limine panics at boot with `PANIC: elf: Lower half PHDRs are not allowed`.
  - Fix: ensure the linker script is used and places sections at `0xffffffff80000000`.
  - Verify with: `readelf -l zig-out/bin/kernel` (all `LOAD` VAs must be high-half).

- Zig 0.16-dev Debug build issue:
  - `zig build -Doptimize=Debug iso` can crash (Zig segfault) when linking this freestanding kernel with LLD + linker script.
  - Workaround implemented: kernel optimization mode is decoupled from global optimize.
    - Default kernel mode: `ReleaseSafe`.
    - Override with: `-Dkernel-optimize=ReleaseSmall|ReleaseFast|Debug`.

- ISO creation:
  - `xorriso` flags include `-hfsplus -apm-block-size 2048` to avoid GPT/APM related issues.
  - `limine bios-install` may print GPT->MBR conversion warnings; the build currently proceeds.

## Useful Commands

- Build ISO: `zig build iso`
- Run in QEMU: `zig build run`
- Force smaller kernel: `zig build -Dkernel-optimize=ReleaseSmall iso`
- Inspect kernel program headers: `readelf -l zig-out/bin/kernel`
- Update vendored subtrees: `./scripts/sync-subtrees.sh`
