const Frame = @import("../frame.zig").Frame;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Block = @import("block.zig").Block;
const text = @import("../text.zig");

pub const Tabs = struct {
    titles: []const []const u8,
    selected: usize = 0,
    style: Style = .{ .fg = .bright_black },
    active_style: Style = .{ .fg = .bright_white, .modifier = .{ .bold = true } },
    divider_style: Style = .{ .fg = .bright_black },
    block: ?Block = null,

    pub fn render(self: Tabs, frame: *Frame, area: Rect) void {
        var inner = area;
        if (self.block) |b| {
            b.render(frame, area);
            inner = b.inner(area);
        }
        if (inner.width == 0 or inner.height == 0) return;

        const y = inner.y;
        var x = inner.x;
        const end_x: u16 = inner.x + inner.width;
        const divider = self.style.patch(self.divider_style);

        // Paint entire tab row first.
        var fill_x = inner.x;
        while (fill_x < end_x) : (fill_x += 1) {
            frame.buffer.setSymbol(fill_x, y, ' ', self.style);
        }

        var i: usize = 0;
        while (i < self.titles.len and x < end_x) : (i += 1) {
            const is_active = i == self.selected;
            const s = if (is_active) self.style.patch(self.active_style) else self.style;

            if (i > 0 and x < end_x) {
                frame.buffer.setSymbol(x, y, ' ', divider);
                x += 1;
                if (x < end_x) {
                    frame.buffer.setSymbol(x, y, ' ', divider);
                    x += 1;
                }
            }

            if (x >= end_x) break;
            frame.buffer.setSymbol(x, y, '[', s);
            x += 1;

            var tmp: [128]u8 = undefined;
            const rem = if (x + 1 < end_x) @as(usize, end_x - x - 1) else 0;
            const label = text.ellipsizeAscii(self.titles[i], rem, &tmp);
            frame.buffer.writeText(x, y, label, s);
            x += @as(u16, @intCast(label.len));

            if (x < end_x) {
                frame.buffer.setSymbol(x, y, ']', s);
                x += 1;
            }
        }
    }
};
