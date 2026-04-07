const Frame = @import("../frame.zig").Frame;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Block = @import("block.zig").Block;
const text = @import("../text.zig");

pub const NavEntry = struct {
    label: []const u8,
    style: Style = .{},
    active: bool = false,
    unread: bool = false,
    no_key: bool = false,
    online: bool = false,
};

pub const NavList = struct {
    title: ?[]const u8 = null,
    entries: []const NavEntry,
    style: Style = .{},
    active_marker_style: Style = .{ .fg = .bright_white },
    active_style: Style = .{ .modifier = .{ .bold = true } },
    unread_style: Style = .{ .fg = .bright_yellow },
    no_key_style: Style = .{ .fg = .bright_black },
    online_style: Style = .{ .fg = .bright_green },
    block: ?Block = null,

    pub fn render(self: NavList, frame: *Frame, area: Rect) void {
        var inner = area;
        if (self.block) |b| {
            b.render(frame, area);
            inner = b.inner(area);
        }
        if (inner.width == 0 or inner.height == 0) return;

        // Fill entire nav panel content area to avoid background gaps.
        var fy: u16 = inner.y;
        while (fy < inner.y + inner.height) : (fy += 1) {
            var fx: u16 = inner.x;
            while (fx < inner.x + inner.width) : (fx += 1) {
                frame.buffer.setSymbol(fx, fy, ' ', self.style);
            }
        }

        var row: usize = 0;
        if (self.title) |t| {
            if (row < inner.height) {
                frame.buffer.writeText(inner.x, inner.y, t, self.style);
                row += 1;
            }
        }

        var i: usize = 0;
        while (i < self.entries.len and row < inner.height) : (i += 1) {
            const e = self.entries[i];
            const y = inner.y + @as(u16, @intCast(row));
            const line_style = if (e.active)
                self.style.patch(e.style).patch(self.active_style)
            else if (e.online)
                self.style.patch(e.style).patch(self.online_style)
            else
                self.style.patch(e.style);
            const marker_style = if (e.active) self.style.patch(self.active_marker_style) else self.style;
            const unread_style = self.style.patch(self.unread_style);
            const no_key_style = self.style.patch(self.no_key_style);
            const marker: []const u8 = if (e.active) "▶ " else "  ";
            frame.buffer.writeText(inner.x, y, marker, marker_style);

            var tmp: [256]u8 = undefined;
            const left_cols = @as(usize, inner.width) -| 2;
            const label = text.ellipsizeAscii(e.label, left_cols, &tmp);
            frame.buffer.writeText(inner.x + 2, y, label, line_style);

            var suffix_x = inner.x + 2 + @as(u16, @intCast(label.len));
            if (e.unread and suffix_x < inner.x + inner.width) {
                frame.buffer.setSymbol(suffix_x, y, ' ', self.style);
                suffix_x += 1;
                if (suffix_x < inner.x + inner.width) {
                    frame.buffer.setText(suffix_x, y, "●", 1, unread_style);
                    suffix_x += 1;
                }
            }
            if (e.no_key and suffix_x < inner.x + inner.width) {
                frame.buffer.setSymbol(suffix_x, y, ' ', self.style);
                suffix_x += 1;
                if (suffix_x < inner.x + inner.width) {
                    frame.buffer.setSymbol(suffix_x, y, '?', no_key_style);
                }
            }
            row += 1;
        }
    }
};
