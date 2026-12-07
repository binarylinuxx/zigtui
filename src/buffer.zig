const std = @import("std");
const Rect = @import("geometry.zig").Rect;
const Style = @import("style.zig").Style;
const unicode = @import("unicode.zig");

pub const Cell = struct {
    symbol: [32]u8 = [_]u8{' '} ++ @as([31]u8, @splat(0)),
    symbol_len: u8 = 1,
    continuation: bool = false,
    style: Style = .{},

    pub fn setText(self: *Cell, text: []const u8, style: Style) void {
        const n: usize = @min(text.len, self.symbol.len);
        @memset(self.symbol[0..], 0);
        std.mem.copyForwards(u8, self.symbol[0..n], text[0..n]);
        self.symbol_len = @intCast(n);
        self.continuation = false;
        self.style = style;
    }

    pub fn blank(style: Style) Cell {
        var cell: Cell = .{};
        cell.setText(" ", style);
        return cell;
    }
};

pub const Buffer = struct {
    allocator: std.mem.Allocator,
    width: u16,
    height: u16,
    cells: []Cell,

    pub fn init(allocator: std.mem.Allocator, width: u16, height: u16) !Buffer {
        const total = @as(usize, width) * @as(usize, height);
        const cells = try allocator.alloc(Cell, total);
        var self = Buffer{
            .allocator = allocator,
            .width = width,
            .height = height,
            .cells = cells,
        };
        self.clear();
        return self;
    }

    pub fn deinit(self: *Buffer) void {
        self.allocator.free(self.cells);
    }

    pub fn clear(self: *Buffer) void {
        for (self.cells) |*cell| {
            cell.* = .{};
        }
    }

    pub fn area(self: Buffer) Rect {
        return .{ .x = 0, .y = 0, .width = self.width, .height = self.height };
    }

    pub fn resize(self: *Buffer, width: u16, height: u16) !void {
        if (self.width == width and self.height == height) return;

        self.allocator.free(self.cells);
        self.width = width;
        self.height = height;
        const total = @as(usize, width) * @as(usize, height);
        self.cells = try self.allocator.alloc(Cell, total);
        self.clear();
    }

    pub fn setCell(self: *Buffer, x: u16, y: u16, cell: Cell) void {
        if (x >= self.width or y >= self.height) return;
        const idx = @as(usize, y) * @as(usize, self.width) + @as(usize, x);
        self.cells[idx] = cell;
    }

    pub fn setSymbol(self: *Buffer, x: u16, y: u16, symbol: u8, style: Style) void {
        var data: [1]u8 = .{symbol};
        self.setText(x, y, data[0..], 1, style);
    }

    pub fn setText(self: *Buffer, x: u16, y: u16, text: []const u8, display_width: u8, style: Style) void {
        if (x >= self.width or y >= self.height) return;
        if (display_width == 0) return;

        const needed: u16 = display_width;
        if (x + needed > self.width) return;

        const idx = @as(usize, y) * @as(usize, self.width) + @as(usize, x);
        self.cells[idx].setText(text, style);

        var i: u16 = 1;
        while (i < needed) : (i += 1) {
            const next_idx = idx + i;
            self.cells[next_idx] = Cell.blank(style);
            self.cells[next_idx].symbol_len = 0;
            self.cells[next_idx].continuation = true;
        }
    }

    pub fn appendCombining(self: *Buffer, x: u16, y: u16, text: []const u8) void {
        if (x >= self.width or y >= self.height) return;
        const idx = @as(usize, y) * @as(usize, self.width) + @as(usize, x);
        var cell = &self.cells[idx];

        if (cell.continuation) return;
        const start = @as(usize, cell.symbol_len);
        if (start >= cell.symbol.len) return;
        const n: usize = @min(text.len, cell.symbol.len - start);
        std.mem.copyForwards(u8, cell.symbol[start .. start + n], text[0..n]);
        cell.symbol_len += @intCast(n);
    }

    pub fn writeText(self: *Buffer, x: u16, y: u16, text: []const u8, style: Style) void {
        if (y >= self.height) return;

        var i: usize = 0;
        var cursor: u16 = x;
        while (i < text.len and cursor < self.width) {
            if (text[i] == '\n') break;

            const grapheme = unicode.nextGrapheme(text, i);
            if (grapheme.byte_len == 0) break;
            i += grapheme.byte_len;

            if (grapheme.width == 0) {
                if (cursor > x) {
                    self.appendCombining(cursor - 1, y, grapheme.bytes);
                }
                continue;
            }

            if (cursor + grapheme.width > self.width) break;
            self.setText(cursor, y, grapheme.bytes, grapheme.width, style);
            cursor += grapheme.width;
        }
    }
};

test "buffer writes text" {
    var buf = try Buffer.init(std.testing.allocator, 8, 2);
    defer buf.deinit();
    buf.writeText(1, 0, "zig", .{});

    const idx = @as(usize, 0) * @as(usize, buf.width) + 1;
    try std.testing.expectEqual(@as(u8, 'z'), buf.cells[idx].symbol[0]);
}
