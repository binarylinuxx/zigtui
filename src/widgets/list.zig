const Frame = @import("../frame.zig").Frame;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Block = @import("block.zig").Block;

pub const List = struct {
    items: []const []const u8,
    selected: ?usize = null,
    style: Style = .{},
    highlight_style: Style = .{ .modifier = .{ .bold = true } },
    block: ?Block = null,

    pub fn render(self: List, frame: *Frame, area: Rect) void {
        var inner = area;
        if (self.block) |block| {
            block.render(frame, area);
            inner = block.inner(area);
        }

        if (inner.width == 0 or inner.height == 0) return;

        var y = inner.y;
        var i: usize = 0;
        while (i < self.items.len and y < inner.y + inner.height) : (i += 1) {
            const item = self.items[i];
            const is_selected = self.selected != null and self.selected.? == i;

            const marker: []const u8 = if (is_selected) "> " else "  ";
            const marker_len: u16 = @intCast(marker.len);
            const style = if (is_selected) self.highlight_style else self.style;

            // Clear full row with row style to avoid stale trailing cells.
            var cx: u16 = 0;
            while (cx < inner.width) : (cx += 1) {
                frame.buffer.setSymbol(inner.x + cx, y, ' ', style);
            }

            frame.buffer.writeText(inner.x, y, marker, style);
            const room = if (inner.width > marker_len) inner.width - marker_len else 0;
            if (room > 0) {
                const len = if (item.len > room) room else item.len;
                frame.buffer.writeText(inner.x + marker_len, y, item[0..len], style);
            }
            y += 1;
        }
    }
};
