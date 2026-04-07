const Buffer = @import("buffer.zig").Buffer;
const Rect = @import("geometry.zig").Rect;

pub const Frame = struct {
    buffer: *Buffer,
    area: Rect,

    pub fn init(buffer: *Buffer, area: Rect) Frame {
        return .{ .buffer = buffer, .area = area };
    }

    pub fn renderWidget(self: *Frame, widget: anytype, area: Rect) void {
        const clipped = area.intersection(self.area);
        if (clipped.width == 0 or clipped.height == 0) return;
        widget.render(self, clipped);
    }
};
