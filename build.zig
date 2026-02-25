const std = @import("std");

// Although this function looks imperative, it does not perform the build
// directly and instead it mutates the build graph (`b`) that will be then
// executed by an external runner. The functions in `std.Build` implement a DSL
// for defining build steps and express dependencies between them, allowing the
// build runner to parallelize the build automatically (and the cache system to
// know when a step doesn't need to be re-run).
pub fn build(b: *std.Build) void {
    const optimize = b.standardOptimizeOption(.{});

    // Workaround: Zig 0.16-dev currently segfaults when linking this freestanding
    // kernel in Debug mode with LLD + linker script. Use a separate optimization
    // mode for the kernel, defaulting to a bootable configuration.
    const kernel_optimize = b.option(std.builtin.OptimizeMode, "kernel-optimize", "Optimization mode for the kernel") orelse .ReleaseSafe;

    const target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .freestanding,
        .abi = .none,
    });

    const limine_dep = b.dependency("limine", .{});
    const limine_protocol_dep = b.dependency("limine-protocol", .{});

    const limine_host = b.addExecutable(.{
        .name = "limine",
        .root_module = b.createModule(.{
            .target = b.graph.host,
            .optimize = optimize,
            .link_libc = true,
        }),
    });
    limine_host.root_module.addCSourceFile(.{
        .file = limine_dep.path("limine.c"),
        .flags = &.{"-std=c99"},
    });

    const kernel = b.addExecutable(.{
        .name = "kernel",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/kernel.zig"),
            .target = target,
            .optimize = kernel_optimize,
            .code_model = .kernel,
            .strip = kernel_optimize == .ReleaseFast or kernel_optimize == .ReleaseSmall,
            .single_threaded = true,
            .unwind_tables = .none,
            .stack_protector = false,
            .stack_check = false,
            .red_zone = false,
        }),
    });
    kernel.use_lld = true;
    kernel.entry = .{ .symbol_name = "kmain" };
    kernel.setLinkerScript(b.path("src/x86_64.ld"));
    kernel.root_module.addIncludePath(limine_protocol_dep.path("include"));

    b.installArtifact(kernel);

    const iso_step = b.step("iso", "Build bootable Limine ISO");

    const wf = b.addWriteFiles();
    const iso_root = wf.getDirectory();

    _ = wf.addCopyFile(kernel.getEmittedBin(), "boot/kernel");
    _ = wf.addCopyFile(b.path("src/limine.conf"), "boot/limine/limine.conf");

    _ = wf.addCopyFile(limine_dep.path("limine-bios.sys"), "boot/limine/limine-bios.sys");
    _ = wf.addCopyFile(limine_dep.path("limine-bios-cd.bin"), "boot/limine/limine-bios-cd.bin");
    _ = wf.addCopyFile(limine_dep.path("limine-uefi-cd.bin"), "boot/limine/limine-uefi-cd.bin");
    _ = wf.addCopyFile(limine_dep.path("BOOTX64.EFI"), "EFI/BOOT/BOOTX64.EFI");
    _ = wf.addCopyFile(limine_dep.path("BOOTIA32.EFI"), "EFI/BOOT/BOOTIA32.EFI");

    const mkiso = b.addSystemCommand(&.{
        "xorriso",
        "-as",
        "mkisofs",
        "-R",
        "-r",
        "-J",
        "-b",
        "boot/limine/limine-bios-cd.bin",
        "-no-emul-boot",
        "-boot-load-size",
        "4",
        "-boot-info-table",
        "-hfsplus",
        "-apm-block-size",
        "2048",
        "--efi-boot",
        "boot/limine/limine-uefi-cd.bin",
        "-efi-boot-part",
        "--efi-boot-image",
        "--protective-msdos-label",
    });
    mkiso.addDirectoryArg(iso_root);
    mkiso.addArg("-o");
    const iso_out = mkiso.addOutputFileArg("kernel.iso");

    const bios_install = b.addRunArtifact(limine_host);
    bios_install.addArg("bios-install");
    bios_install.addFileArg(iso_out);

    iso_step.dependOn(&mkiso.step);
    iso_step.dependOn(&bios_install.step);

    const run_step = b.step("run", "Run ISO in QEMU");
    const qemu = b.addSystemCommand(&.{
        "qemu-system-x86_64",
        "-M",
        "q35",
        "-m",
        "512M",
        "-cdrom",
    });
    qemu.addFileArg(iso_out);
    run_step.dependOn(&bios_install.step);
    run_step.dependOn(&qemu.step);
}
