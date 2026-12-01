// Build only the static library consumed by process-daemon. The full Ghostty
// build graph also resolves fonts, themes, and desktop application libraries.
const std = @import("std");
const buildpkg = @import("src/build/main.zig");

pub fn build(b: *std.Build) !void {
    const config = try buildpkg.Config.init(b, @import("build.zig.zon").version, "0.1.0-dev");
    const deps = try buildpkg.SharedDeps.init(b, &config);
    const mod = try buildpkg.GhosttyZig.init(b, &config, &deps);
    const vt = try buildpkg.GhosttyLibVt.initStatic(b, &mod);
    b.getInstallStep().dependOn(&b.addInstallLibFile(vt.output, "libghostty-vt.a").step);
}
