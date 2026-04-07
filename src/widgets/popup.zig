const Frame = @import("../frame.zig").Frame;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Block = @import("block.zig").Block;
const Paragraph = @import("paragraph.zig").Paragraph;

pub const Popup = struct {
    title: ?[]const u8 = null,
    text: []const u8,
    width: u16,
    height: u16,
    style: Style = .{},
    block_style: Style = .{},
    border_set: @import("block.zig").BorderSet = @import("block.zig").BorderSet.plain(),

    pub fn render(self: Popup, frame: *Frame, area: Rect) void {
        const popup_area = area.centered(self.width, self.height);
        if (popup_area.width == 0 or popup_area.height == 0) return;

        var y: u16 = popup_area.y;
        while (y < popup_area.y + popup_area.height) : (y += 1) {
            var x: u16 = popup_area.x;
            while (x < popup_area.x + popup_area.width) : (x += 1) {
                frame.buffer.setSymbol(x, y, ' ', self.style);
            }
        }

        const blk = Block{
            .title = self.title,
            .style = self.style.patch(self.block_style),
            .border_set = self.border_set,
        };
        blk.render(frame, popup_area);

        const p = Paragraph{
            .text = self.text,
            .style = self.style,
            .wrap = true,
        };
        p.render(frame, blk.inner(popup_area));
    }
};
