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

    fn utf8LenForward(s: []const u8, pos: usize) usize {
        if (pos >= s.len) return 0;
        const b = s[pos];
        if ((b & 0x80) == 0) return 1;
        if ((b & 0xE0) == 0xC0) return 2;
        if ((b & 0xF0) == 0xE0) return 3;
        if ((b & 0xF8) == 0xF0) return 4;
        return 1;
    }

    fn displayWidth(s: []const u8) usize {
        var i: usize = 0;
        var w: usize = 0;
        while (i < s.len) {
            const n = utf8LenForward(s, i);
            _ = n;
            i += n;
            w += 1;
        }
        return w;
    }

    fn byteOffsetAtDisplay(s: []const u8, target_col: usize) usize {
        var i: usize = 0;
        var col: usize = 0;
        while (i < s.len and col < target_col) {
            const n = utf8LenForward(s, i);
            i += n;
            col += 1;
        }
        return i;
    }

    fn displayColAtByte(s: []const u8, byte_pos: usize) usize {
        var i: usize = 0;
        var col: usize = 0;
        while (i < byte_pos and i < s.len) {
            const n = utf8LenForward(s, i);
            i += n;
            col += 1;
        }
        return col;
    }

    pub fn render(self: Input, frame: *Frame, area: Rect) void {
        var inner = area;
        if (self.block) |b| {
            b.render(frame, area);
            inner = b.inner(area);
        }
        if (inner.width == 0 or inner.height == 0) return;

        const y = inner.y;
        const prompt_cols: usize = if (self.prompt) |p| displayWidth(p) else 0;
        const content_width = if (inner.width > prompt_cols) inner.width - prompt_cols else 0;

        if (prompt_cols > 0 and inner.width > 0) {
            frame.buffer.writeText(inner.x, y, self.prompt.?, self.placeholder_style);
        }

        if (content_width == 0) return;

        const source = if (self.value.len == 0 and self.placeholder != null) self.placeholder.? else self.value;
        const draw_style = if (self.value.len == 0 and self.placeholder != null) self.placeholder_style else self.style;

        if (self.value.len == 0 and self.placeholder != null) {
            var tmp: [512]u8 = undefined;
            const drawn = text.ellipsizeAscii(source, content_width, &tmp);
            frame.buffer.writeText(inner.x + @as(u16, @intCast(prompt_cols)), y, drawn, draw_style);
            const drawn_w = displayWidth(drawn);
            var i: u16 = @intCast(drawn_w);
            while (i < content_width) : (i += 1) {
                frame.buffer.setSymbol(inner.x + @as(u16, @intCast(prompt_cols)) + i, y, ' ', draw_style);
            }
            return;
        }

        const total_cols = displayWidth(source);
        const cursor_col = displayColAtByte(source, self.cursor);

        var scroll_col: usize = 0;
        if (total_cols > content_width) {
            if (cursor_col >= content_width) {
                scroll_col = cursor_col - content_width + 1;
            }
        }

        const start_byte = byteOffsetAtDisplay(source, scroll_col);
        const end_byte = byteOffsetAtDisplay(source, scroll_col + content_width);
        const drawn = source[start_byte..end_byte];

        frame.buffer.writeText(inner.x + @as(u16, @intCast(prompt_cols)), y, drawn, draw_style);

        const drawn_w = displayWidth(drawn);
        var i: u16 = @intCast(drawn_w);
        while (i < content_width) : (i += 1) {
            frame.buffer.setSymbol(inner.x + @as(u16, @intCast(prompt_cols)) + i, y, ' ', draw_style);
        }

        if (!self.show_cursor) return;

        const rel_cursor = cursor_col -| scroll_col;
        const cursor_x: u16 = inner.x + @as(u16, @intCast(prompt_cols)) + @as(u16, @intCast(@min(rel_cursor, @as(usize, content_width - 1))));

        const cursor_byte = byteOffsetAtDisplay(source, scroll_col + rel_cursor);
        const ch: u8 = if (cursor_byte < source.len) source[cursor_byte] else ' ';
        frame.buffer.setSymbol(cursor_x, y, ch, self.cursor_style);
    }
};
