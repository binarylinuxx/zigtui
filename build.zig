const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const zigtui_mod = b.addModule("zigtui", .{
        .root_source_file = b.path("src/zigtui.zig"),
        .target = target,
        .optimize = optimize,
    });

    const lib_root = b.createModule(.{
        .root_source_file = b.path("src/zigtui.zig"),
        .target = target,
        .optimize = optimize,
    });

    const lib = b.addLibrary(.{
        .name = "zigtui",
        .root_module = lib_root,
        .linkage = .static,
    });
    b.installArtifact(lib);

    const example_root = b.createModule(.{
        .root_source_file = b.path("examples/demo.zig"),
        .target = target,
        .optimize = optimize,
    });
    example_root.addImport("zigtui", zigtui_mod);

    const example = b.addExecutable(.{
        .name = "zigtui-demo",
        .root_module = example_root,
    });
    b.installArtifact(example);

    const run_example = b.addRunArtifact(example);
    if (b.args) |args| run_example.addArgs(args);

    const run_step = b.step("run", "Run zigtui demo");
    run_step.dependOn(&run_example.step);

    const tests_root = b.createModule(.{
        .root_source_file = b.path("src/zigtui.zig"),
        .target = target,
        .optimize = optimize,
    });

    const tests = b.addTest(.{
        .root_module = tests_root,
    });
    const run_tests = b.addRunArtifact(tests);
    const test_step = b.step("test", "Run zigtui tests");
    test_step.dependOn(&run_tests.step);
}
