const Frame = @import("../frame.zig").Frame;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const unicode = @import("../unicode.zig");
const Block = @import("block.zig").Block;

pub const Paragraph = struct {
    text: []const u8,
    style: Style = .{},
    block: ?Block = null,
    wrap: bool = true,

    pub fn render(self: Paragraph, frame: *Frame, area: Rect) void {
        var inner = area;
        if (self.block) |block| {
            block.render(frame, area);
            inner = block.inner(area);
        }

        if (inner.width == 0 or inner.height == 0) return;

        var x = inner.x;
        var y = inner.y;
        var i: usize = 0;
        while (i < self.text.len and y < inner.y + inner.height) {
            if (self.text[i] == '\n') {
                i += 1;
                x = inner.x;
                y += 1;
                continue;
            }

            const g = unicode.nextGrapheme(self.text, i);
            if (g.byte_len == 0) break;
            i += g.byte_len;

            if (g.width == 0) {
                if (x > inner.x) frame.buffer.appendCombining(x - 1, y, g.bytes);
                continue;
            }

            if (x + g.width > inner.x + inner.width) {
                if (!self.wrap) break;
                x = inner.x;
                y += 1;
                if (y >= inner.y + inner.height) break;
            }

            frame.buffer.setText(x, y, g.bytes, g.width, self.style);
            x += g.width;
        }
    }
};
