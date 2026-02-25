pub export var limine_base_revision: [3]u64 linksection(".limine_requests") = .{
    0xf9562b2d5c95a6c8,
    0x6a7b384944536bdc,
    5,
};

pub export var limine_requests_start_marker: [4]u64 linksection(".limine_requests_start") = .{
    0xf6b8f4b39de7d1ae,
    0xfab91a6940fcb9cf,
    0x785c6ed015d3e316,
    0x181e920a7852b9d9,
};

pub export var limine_requests_end_marker: [2]u64 linksection(".limine_requests_end") = .{
    0xadc0e0531bb10d03,
    0x9572709f31764c62,
};

pub export fn kmain() noreturn {
    const rev: *volatile u64 = @ptrCast(&limine_base_revision[2]);
    if (rev.* != 0) {
        while (true) {
            asm volatile ("hlt");
        }
    }

    while (true) {
        asm volatile ("hlt");
    }
}
