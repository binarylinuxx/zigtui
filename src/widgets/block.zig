const Frame = @import("../frame.zig").Frame;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const unicode = @import("../unicode.zig");

pub const Borders = packed struct(u4) {
    top: bool = true,
    right: bool = true,
    bottom: bool = true,
    left: bool = true,

    pub fn none() Borders {
        return .{ .top = false, .right = false, .bottom = false, .left = false };
    }

    pub fn all() Borders {
        return .{};
    }
};

pub const TitleMode = enum {
    inline_top,
    separate_row,
};

pub const BorderGlyph = struct {
    bytes: []const u8,
    width: u8,
};

fn glyph(comptime s: []const u8) BorderGlyph {
    return .{ .bytes = s, .width = 1 };
}

pub const BorderSet = struct {
    top: BorderGlyph,
    right: BorderGlyph,
    bottom: BorderGlyph,
    left: BorderGlyph,
    top_left: BorderGlyph,
    top_right: BorderGlyph,
    bottom_left: BorderGlyph,
    bottom_right: BorderGlyph,

    pub fn ascii() BorderSet {
        return .{
            .top = glyph("-"),
            .right = glyph("|"),
            .bottom = glyph("-"),
            .left = glyph("|"),
            .top_left = glyph("+"),
            .top_right = glyph("+"),
            .bottom_left = glyph("+"),
            .bottom_right = glyph("+"),
        };
    }

    pub fn rounded() BorderSet {
        return .{
            .top = .{ .bytes = "─", .width = 1 },
            .right = .{ .bytes = "│", .width = 1 },
            .bottom = .{ .bytes = "─", .width = 1 },
            .left = .{ .bytes = "│", .width = 1 },
            .top_left = .{ .bytes = "╭", .width = 1 },
            .top_right = .{ .bytes = "╮", .width = 1 },
            .bottom_left = .{ .bytes = "╰", .width = 1 },
            .bottom_right = .{ .bytes = "╯", .width = 1 },
        };
    }

    pub fn plain() BorderSet {
        return .{
            .top = .{ .bytes = "─", .width = 1 },
            .right = .{ .bytes = "│", .width = 1 },
            .bottom = .{ .bytes = "─", .width = 1 },
            .left = .{ .bytes = "│", .width = 1 },
            .top_left = .{ .bytes = "┌", .width = 1 },
            .top_right = .{ .bytes = "┐", .width = 1 },
            .bottom_left = .{ .bytes = "└", .width = 1 },
            .bottom_right = .{ .bytes = "┘", .width = 1 },
        };
    }
};

pub const Block = struct {
    title: ?[]const u8 = null,
    title_bottom: ?[]const u8 = null,
    style: Style = .{},
    borders: Borders = Borders.all(),
    title_mode: TitleMode = .inline_top,
    border_set: BorderSet = BorderSet.ascii(),

    pub fn inner(self: Block, area: Rect) Rect {
        var x = area.x;
        var y = area.y;
        var width = area.width;
        var height = area.height;

        if (self.borders.left and width > 0) {
            x += 1;
            width -= 1;
        }
        if (self.borders.right and width > 0) {
            width -= 1;
        }
        if (self.borders.top and height > 0) {
            y += 1;
            height -= 1;
        }
        if (self.borders.bottom and height > 0) {
            height -= 1;
        }

        if (self.title != null and self.title_mode == .separate_row and height > 0) {
            y += 1;
            height -= 1;
        }

        return .{ .x = x, .y = y, .width = width, .height = height };
    }

    pub fn render(self: Block, frame: *Frame, area: Rect) void {
        if (area.width == 0 or area.height == 0) return;

        // Always paint block background across the full rectangle first.
        // This prevents visual cutoffs/artifacts when child widgets render shorter lines.
        var bg_y: u16 = area.y;
        while (bg_y < area.y + area.height) : (bg_y += 1) {
            var bg_x: u16 = area.x;
            while (bg_x < area.x + area.width) : (bg_x += 1) {
                frame.buffer.setSymbol(bg_x, bg_y, ' ', self.style);
            }
        }

        const right = area.x + area.width - 1;
        const bottom = area.y + area.height - 1;

        const inner_left = area.x + (if (self.borders.left and area.width > 0) @as(u16, 1) else 0);
        const inner_right = right - (if (self.borders.right and area.width > 0) @as(u16, 1) else 0);
        const inner_top = area.y + (if (self.borders.top and area.height > 0) @as(u16, 1) else 0);
        const inner_bottom = bottom - (if (self.borders.bottom and area.height > 0) @as(u16, 1) else 0);

        if (self.borders.top and inner_left <= inner_right) {
            var x = inner_left;
            while (x <= inner_right) : (x += 1) {
                frame.buffer.setText(x, area.y, self.border_set.top.bytes, self.border_set.top.width, self.style);
            }
        }

        if (self.borders.bottom and inner_left <= inner_right) {
            var x = inner_left;
            while (x <= inner_right) : (x += 1) {
                frame.buffer.setText(x, bottom, self.border_set.bottom.bytes, self.border_set.bottom.width, self.style);
            }
        }

        if (self.borders.left and inner_top <= inner_bottom) {
            var y = inner_top;
            while (y <= inner_bottom) : (y += 1) {
                frame.buffer.setText(area.x, y, self.border_set.left.bytes, self.border_set.left.width, self.style);
            }
        }

        if (self.borders.right and inner_top <= inner_bottom) {
            var y = inner_top;
            while (y <= inner_bottom) : (y += 1) {
                frame.buffer.setText(right, y, self.border_set.right.bytes, self.border_set.right.width, self.style);
            }
        }

        if (self.borders.top and self.borders.left) frame.buffer.setText(area.x, area.y, self.border_set.top_left.bytes, self.border_set.top_left.width, self.style);
        if (self.borders.top and self.borders.right) frame.buffer.setText(right, area.y, self.border_set.top_right.bytes, self.border_set.top_right.width, self.style);
        if (self.borders.bottom and self.borders.left) frame.buffer.setText(area.x, bottom, self.border_set.bottom_left.bytes, self.border_set.bottom_left.width, self.style);
        if (self.borders.bottom and self.borders.right) frame.buffer.setText(right, bottom, self.border_set.bottom_right.bytes, self.border_set.bottom_right.width, self.style);

        if (self.title) |title| {
            switch (self.title_mode) {
                .inline_top => drawInlineTopTitle(self, frame, area, title),
                .separate_row => drawSeparateTitle(self, frame, area, title),
            }
        }

        if (self.title_bottom) |title| {
            drawInlineBottomTitle(self, frame, area, title);
        }
    }
};

fn drawInlineTopTitle(block: Block, frame: *Frame, area: Rect, title: []const u8) void {
    if (!block.borders.top) return;

    const right = area.x + area.width - 1;
    // x0..x1 inclusive: the inner span between corners
    const x0 = area.x + (if (block.borders.left and area.width > 0) @as(u16, 1) else 0);
    const x1 = right - (if (block.borders.right and area.width > 0) @as(u16, 1) else 0);
    if (x0 > x1) return;

    const total_cols = @as(usize, x1 - x0 + 1);
    // layout: "-" + " " + title + " " + "---..."
    // minimum 4 cols to fit anything
    if (total_cols < 4) return;

    // measure title display width in columns
    // available columns for title text: total - 3 (for "- " prefix and " " suffix)
    const avail = if (total_cols > 3) total_cols - 3 else 0;
    // clamp title to available columns, tracking both bytes and display cols
    var used_cols: usize = 0;
    var used_bytes: usize = 0;
    var ti: usize = 0;
    while (ti < title.len and used_cols < avail) {
        const g = unicode.nextGrapheme(title, ti);
        if (g.byte_len == 0) break;
        if (used_cols + g.width > avail) break;
        used_cols += g.width;
        used_bytes += g.byte_len;
        ti += g.byte_len;
    }

    // draw: x0 = top_glyph, x0+1 = " ", title, " ", rest = top_glyph
    var cursor = x0;
    frame.buffer.setText(cursor, area.y, block.border_set.top.bytes, block.border_set.top.width, block.style);
    cursor += block.border_set.top.width;
    frame.buffer.setSymbol(cursor, area.y, ' ', block.style);
    cursor += 1;
    if (used_bytes > 0) {
        frame.buffer.writeText(cursor, area.y, title[0..used_bytes], block.style);
        cursor += @as(u16, @intCast(used_cols));
    }
    if (cursor <= x1) {
        frame.buffer.setSymbol(cursor, area.y, ' ', block.style);
        cursor += 1;
    }
    while (cursor <= x1) : (cursor += 1) {
        frame.buffer.setText(cursor, area.y, block.border_set.top.bytes, block.border_set.top.width, block.style);
    }
}

fn drawSeparateTitle(block: Block, frame: *Frame, area: Rect, title: []const u8) void {
    const right = area.x + area.width - 1;
    const bottom = area.y + area.height - 1;

    const y = if (block.borders.top and area.height > 1) area.y + 1 else area.y;
    if (y > bottom) return;

    const x0 = area.x + (if (block.borders.left and area.width > 0) @as(u16, 1) else 0);
    const x1 = right - (if (block.borders.right and area.width > 0) @as(u16, 1) else 0);
    if (x0 > x1) return;

    var x = x0;
    while (x <= x1) : (x += 1) {
        frame.buffer.setSymbol(x, y, ' ', block.style);
    }

    const max_len = @as(usize, x1 - x0 + 1);
    const len = if (title.len > max_len) max_len else title.len;
    if (len > 0) {
        frame.buffer.writeText(x0, y, title[0..len], block.style);
    }
}

fn drawInlineBottomTitle(block: Block, frame: *Frame, area: Rect, title: []const u8) void {
    if (!block.borders.bottom) return;

    const right = area.x + area.width - 1;
    const y = area.y + area.height - 1;
    const x0 = area.x + (if (block.borders.left and area.width > 0) @as(u16, 1) else 0);
    const x1 = right - (if (block.borders.right and area.width > 0) @as(u16, 1) else 0);
    if (x0 > x1) return;

    const total_cols = @as(usize, x1 - x0 + 1);
    if (total_cols < 4) return;

    const avail = if (total_cols > 3) total_cols - 3 else 0;
    var used_cols: usize = 0;
    var used_bytes: usize = 0;
    var ti: usize = 0;
    while (ti < title.len and used_cols < avail) {
        const g = unicode.nextGrapheme(title, ti);
        if (g.byte_len == 0) break;
        if (used_cols + g.width > avail) break;
        used_cols += g.width;
        used_bytes += g.byte_len;
        ti += g.byte_len;
    }

    var cursor = x0;
    frame.buffer.setText(cursor, y, block.border_set.bottom.bytes, block.border_set.bottom.width, block.style);
    cursor += block.border_set.bottom.width;
    frame.buffer.setSymbol(cursor, y, ' ', block.style);
    cursor += 1;
    if (used_bytes > 0) {
        frame.buffer.writeText(cursor, y, title[0..used_bytes], block.style);
        cursor += @as(u16, @intCast(used_cols));
    }
    if (cursor <= x1) {
        frame.buffer.setSymbol(cursor, y, ' ', block.style);
        cursor += 1;
    }
    while (cursor <= x1) : (cursor += 1) {
        frame.buffer.setText(cursor, y, block.border_set.bottom.bytes, block.border_set.bottom.width, block.style);
    }
}
