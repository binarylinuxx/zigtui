const Frame = @import("../frame.zig").Frame;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Block = @import("block.zig").Block;
const text = @import("../text.zig");

pub const Input = struct {
    value: []const u8 = "",
    cursor: usize = 0,
    show_cursor: bool = true,
    placeholder: ?[]const u8 = null,
    prompt: ?[]const u8 = null,
    style: Style = .{},
    placeholder_style: Style = .{ .fg = .bright_black },
    cursor_style: Style = .{ .modifier = .{ .reverse = true } },
    block: ?Block = null,

    pub fn render(self: Input, frame: *Frame, area: Rect) void {
        var inner = area;
        if (self.block) |b| {
            b.render(frame, area);
            inner = b.inner(area);
        }
        if (inner.width == 0 or inner.height == 0) return;

        const y = inner.y;
        const prompt_len: usize = if (self.prompt) |p| p.len else 0;
        const content_width = if (inner.width > prompt_len) inner.width - prompt_len else 0;

        if (prompt_len > 0 and inner.width > 0) {
            const prompt_text = if (inner.width < prompt_len) self.prompt.?[0..inner.width] else self.prompt.?;
            frame.buffer.writeText(inner.x, y, prompt_text, self.placeholder_style);
        }

        if (content_width == 0) return;

        const source = if (self.value.len == 0 and self.placeholder != null) self.placeholder.? else self.value;
        const draw_style = if (self.value.len == 0 and self.placeholder != null) self.placeholder_style else self.style;
        var trunc_buf: [512]u8 = undefined;

        const drawn = blk: {
            if (self.value.len == 0 and self.placeholder != null) {
                break :blk text.ellipsizeAscii(source, content_width, &trunc_buf);
            }

            const visible_cols: usize = content_width;
            if (source.len <= visible_cols) break :blk source;

            const start = if (self.cursor >= visible_cols) self.cursor - visible_cols + 1 else 0;
            const end = @min(start + visible_cols, source.len);
            break :blk source[start..end];
        };

        frame.buffer.writeText(inner.x + @as(u16, @intCast(prompt_len)), y, drawn, draw_style);

        var i: u16 = @intCast(drawn.len);
        while (i < content_width) : (i += 1) {
            frame.buffer.setSymbol(inner.x + @as(u16, @intCast(prompt_len)) + i, y, ' ', draw_style);
        }

        if (!self.show_cursor) return;

        const visible_cols: usize = content_width;
        const start = if (self.value.len > visible_cols and self.cursor >= visible_cols) self.cursor - visible_cols + 1 else 0;
        const rel_cursor = self.cursor -| start;
        const cursor_x: u16 = inner.x + @as(u16, @intCast(prompt_len)) + @as(u16, @intCast(@min(rel_cursor, @as(usize, content_width - 1))));
        const cursor_in_text = rel_cursor < drawn.len;
        const ch: u8 = if (cursor_in_text) drawn[rel_cursor] else ' ';
        frame.buffer.setSymbol(cursor_x, y, ch, self.cursor_style);
    }
};
