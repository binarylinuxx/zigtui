const std = @import("std");
const Buffer = @import("buffer.zig").Buffer;
const event = @import("event.zig");
const Frame = @import("frame.zig").Frame;
const Rect = @import("geometry.zig").Rect;
const AnsiBackend = @import("backend/ansi.zig").AnsiBackend;
const tty = @import("tty.zig");

pub fn Terminal(comptime WriterType: type) type {
    return struct {
        allocator: std.mem.Allocator,
        buffer: Buffer,
        backend: AnsiBackend(WriterType),
        writer: WriterType,
        raw_mode: ?tty.RawModeGuard = null,
        in_alt_screen: bool = false,

        const Self = @This();

        pub const RunOptions = struct {
            tick_ms: u32 = 100,
        };

        pub fn init(allocator: std.mem.Allocator, writer: WriterType, width: u16, height: u16) !Self {
            return .{
                .allocator = allocator,
                .buffer = try Buffer.init(allocator, width, height),
                .backend = AnsiBackend(WriterType).init(allocator, writer),
                .writer = writer,
            };
        }

        pub fn deinit(self: *Self) void {
            self.leave() catch {};
            self.buffer.deinit();
            self.backend.deinit();
        }

        pub fn resize(self: *Self, width: u16, height: u16) !void {
            try self.buffer.resize(width, height);
            // Invalidate previous buffer so next flush does a full repaint.
            if (self.backend.previous) |*prev| {
                prev.deinit();
                self.backend.previous = null;
            }
        }

        pub fn draw(self: *Self, render_fn: anytype) !void {
            self.buffer.clear();
            var frame = Frame.init(&self.buffer, Rect{
                .x = 0,
                .y = 0,
                .width = self.buffer.width,
                .height = self.buffer.height,
            });
            try render_fn(&frame);
            try self.backend.flush(&self.buffer);
        }

        pub fn enter(self: *Self) !void {
            if (self.in_alt_screen) return;
            self.raw_mode = try tty.RawModeGuard.enter();
            try tty.enterAltScreen(self.writer);
            self.in_alt_screen = true;
            const size = tty.terminalSize();
            try self.resize(size.width, size.height);
        }

        pub fn leave(self: *Self) !void {
            if (!self.in_alt_screen) return;
            try tty.leaveAltScreen(self.writer);
            self.in_alt_screen = false;
            if (self.raw_mode) |guard| guard.leave();
            self.raw_mode = null;
        }

        pub fn run(self: *Self, app: anytype, options: RunOptions) !void {
            try self.enter();
            defer self.leave() catch {};

            var parser = event.Parser{};
            var last_size = tty.terminalSize();
            var running = true;

            while (running) {
                const size = tty.terminalSize();
                if (size.width != last_size.width or size.height != last_size.height) {
                    last_size = size;
                    try self.resize(size.width, size.height);
                    running = try app.onEvent(.{ .resize = size });
                    if (!running) break;
                }

                self.buffer.clear();
                var frame = Frame.init(&self.buffer, Rect{
                    .x = 0,
                    .y = 0,
                    .width = self.buffer.width,
                    .height = self.buffer.height,
                });
                try app.render(&frame);
                try self.backend.flush(&self.buffer);

                const input = try event.pollInput(&parser, @intCast(options.tick_ms));
                if (input) |ev| {
                    running = try app.onEvent(ev);
                } else {
                    running = try app.onEvent(.tick);
                }
            }
        }
    };
}
