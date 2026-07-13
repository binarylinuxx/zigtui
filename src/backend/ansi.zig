const std = @import("std");
const Buffer = @import("../buffer.zig").Buffer;
const Cell = @import("../buffer.zig").Cell;
const Color = @import("../style.zig").Color;
const Modifier = @import("../style.zig").Modifier;
const Style = @import("../style.zig").Style;

pub fn AnsiBackend(comptime WriterType: type) type {
    return struct {
        writer: WriterType,
        /// Previous frame buffer for diffing. null until first flush.
        previous: ?Buffer = null,
        allocator: std.mem.Allocator,

        const Self = @This();

        pub fn init(allocator: std.mem.Allocator, writer: WriterType) Self {
            return .{ .allocator = allocator, .writer = writer };
        }

        pub fn deinit(self: *Self) void {
            if (self.previous) |*prev| prev.deinit();
        }

        /// Discard terminal state after an external write or a known redraw mismatch.
        pub fn invalidate(self: *Self) void {
            if (self.previous) |*prev| prev.deinit();
            self.previous = null;
        }

        pub fn flush(self: *Self, current: *const Buffer) !void {
            var force_full_repaint = false;
            const prev = blk: {
                if (self.previous == null) {
                    self.previous = try Buffer.init(self.allocator, current.width, current.height);
                    force_full_repaint = true;
                    break :blk &self.previous.?;
                }
                const p = &self.previous.?;
                if (p.width != current.width or p.height != current.height) {
                    try p.resize(current.width, current.height);
                    force_full_repaint = true;
                }
                break :blk p;
            };

            var out = std.Io.Writer.Allocating.init(self.allocator);
            defer out.deinit();
            const w = &out.writer;

            if (force_full_repaint) {
                try w.writeAll("\x1b[2J\x1b[H");
            }

            // Track current cursor row/col so we only emit moves when needed.
            var cursor_row: i32 = -1;
            var cursor_col: i32 = -1;
            var current_style: Style = .{};
            var style_dirty = true;

            var y: u16 = 0;
            while (y < current.height) : (y += 1) {
                var x: u16 = 0;
                while (x < current.width) : (x += 1) {
                    const idx = @as(usize, y) * @as(usize, current.width) + @as(usize, x);
                    const new_cell = &current.cells[idx];
                    const old_cell = &prev.cells[idx];

                    // Skip continuation cells – the wide-char leader already painted them.
                    if (new_cell.continuation) {
                        // If old was also continuation and identical, nothing to do.
                        if (old_cell.continuation) continue;
                        // Otherwise fall through: we need to erase/repaint this cell.
                    }

                    // Cheap equality check: skip if unchanged.
                    // A full repaint starts with ED(2), so unchanged cells must be
                    // emitted too; otherwise the terminal remains blank.
                    if (!force_full_repaint and cellEquals(new_cell, old_cell)) continue;

                    // Move cursor if not already positioned here.
                    if (cursor_row != @as(i32, y) or cursor_col != @as(i32, x)) {
                        try w.print("\x1b[{};{}H", .{ y + 1, x + 1 });
                        cursor_row = y;
                        cursor_col = x;
                    }

                    // Emit style change only when it differs from what we last wrote.
                    if (style_dirty or !styleEquals(current_style, new_cell.style)) {
                        try writeStyle(w, new_cell.style);
                        current_style = new_cell.style;
                        style_dirty = false;
                    }

                    if (new_cell.continuation) {
                        // This cell became a continuation (e.g. wide char moved away):
                        // write a space to clear it.
                        try w.writeByte(' ');
                    } else if (new_cell.symbol_len > 0) {
                        try w.writeAll(new_cell.symbol[0..new_cell.symbol_len]);
                    } else {
                        try w.writeByte(' ');
                    }

                    // Advance cursor by display width (leader + continuation cells).
                    cursor_col += @as(i32, @intCast(cellDisplayWidth(current, x, y)));
                    if (cursor_col >= current.width) {
                        cursor_col = -1;
                        cursor_row = -1;
                    }
                }
            }

            try w.writeAll("\x1b[0m");

            // Only hit the fd if there is something to write.
            if (out.written().len > 0) {
                try self.writer.writeAll(out.written());
            }

            // Swap current → previous for next frame.
            std.mem.copyForwards(Cell, prev.cells, current.cells);
        }
    };
}

test "invalidated backend repaints unchanged cells" {
    var output = std.Io.Writer.Allocating.init(std.testing.allocator);
    defer output.deinit();

    var backend = AnsiBackend(*std.Io.Writer).init(std.testing.allocator, &output.writer);
    defer backend.deinit();
    var buffer = try Buffer.init(std.testing.allocator, 4, 1);
    defer buffer.deinit();
    buffer.setSymbol(0, 0, 'A', .{});

    try backend.flush(&buffer);
    output.clearRetainingCapacity();
    backend.invalidate();
    try backend.flush(&buffer);

    try std.testing.expect(std.mem.indexOf(u8, output.written(), "\x1b[2J\x1b[H") != null);
    try std.testing.expect(std.mem.indexOf(u8, output.written(), "A") != null);
}

fn cellEquals(a: *const Cell, b: *const Cell) bool {
    if (a.continuation != b.continuation) return false;
    if (a.symbol_len != b.symbol_len) return false;
    if (!styleEquals(a.style, b.style)) return false;
    return std.mem.eql(u8, a.symbol[0..a.symbol_len], b.symbol[0..b.symbol_len]);
}

fn cellDisplayWidth(buffer: *const Buffer, x: u16, y: u16) u16 {
    const idx = @as(usize, y) * @as(usize, buffer.width) + @as(usize, x);
    if (buffer.cells[idx].continuation) return 1;

    var width: u16 = 1;
    var xx = x + 1;
    while (xx < buffer.width) : (xx += 1) {
        const next_idx = @as(usize, y) * @as(usize, buffer.width) + @as(usize, xx);
        if (!buffer.cells[next_idx].continuation) break;
        width += 1;
    }
    return width;
}

fn styleEquals(a: Style, b: Style) bool {
    return @as(u8, @bitCast(a.modifier)) == @as(u8, @bitCast(b.modifier)) and
        colorEquals(a.fg, b.fg) and
        colorEquals(a.bg, b.bg);
}

fn colorEquals(a: Color, b: Color) bool {
    if (@intFromEnum(a) != @intFromEnum(b)) return false;
    return switch (a) {
        .indexed => |v| v == b.indexed,
        .rgb => |v| v.r == b.rgb.r and v.g == b.rgb.g and v.b == b.rgb.b,
        else => true,
    };
}

fn writeStyle(writer: anytype, style: Style) !void {
    try writer.writeAll("\x1b[0m");
    try writeModifier(writer, style.modifier);
    try writeColor(writer, style.fg, true);
    try writeColor(writer, style.bg, false);
}

fn writeModifier(writer: anytype, modifier: Modifier) !void {
    if (modifier.bold) try writer.writeAll("\x1b[1m");
    if (modifier.dim) try writer.writeAll("\x1b[2m");
    if (modifier.italic) try writer.writeAll("\x1b[3m");
    if (modifier.underline) try writer.writeAll("\x1b[4m");
    if (modifier.blink) try writer.writeAll("\x1b[5m");
    if (modifier.reverse) try writer.writeAll("\x1b[7m");
}

fn writeColor(writer: anytype, color: Color, foreground: bool) !void {
    const base: u8 = if (foreground) 30 else 40;
    const bright_base: u8 = if (foreground) 90 else 100;

    switch (color) {
        .default => try writer.writeAll(if (foreground) "\x1b[39m" else "\x1b[49m"),
        .black => try writeCode(writer, base + 0),
        .red => try writeCode(writer, base + 1),
        .green => try writeCode(writer, base + 2),
        .yellow => try writeCode(writer, base + 3),
        .blue => try writeCode(writer, base + 4),
        .magenta => try writeCode(writer, base + 5),
        .cyan => try writeCode(writer, base + 6),
        .white => try writeCode(writer, base + 7),
        .bright_black => try writeCode(writer, bright_base + 0),
        .bright_red => try writeCode(writer, bright_base + 1),
        .bright_green => try writeCode(writer, bright_base + 2),
        .bright_yellow => try writeCode(writer, bright_base + 3),
        .bright_blue => try writeCode(writer, bright_base + 4),
        .bright_magenta => try writeCode(writer, bright_base + 5),
        .bright_cyan => try writeCode(writer, bright_base + 6),
        .bright_white => try writeCode(writer, bright_base + 7),
        .indexed => |v| {
            if (foreground) {
                try writer.print("\x1b[38;5;{}m", .{v});
            } else {
                try writer.print("\x1b[48;5;{}m", .{v});
            }
        },
        .rgb => |v| {
            if (foreground) {
                try writer.print("\x1b[38;2;{};{};{}m", .{ v.r, v.g, v.b });
            } else {
                try writer.print("\x1b[48;2;{};{};{}m", .{ v.r, v.g, v.b });
            }
        },
    }
}

fn writeCode(writer: anytype, code: u8) !void {
    try writer.print("\x1b[{}m", .{code});
}
