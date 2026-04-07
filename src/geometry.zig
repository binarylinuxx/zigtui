pub const Point = struct {
    x: u16,
    y: u16,
};

pub const Size = struct {
    width: u16,
    height: u16,
};

pub const Rect = struct {
    x: u16,
    y: u16,
    width: u16,
    height: u16,

    pub fn right(self: Rect) u16 {
        return self.x + self.width;
    }

    pub fn bottom(self: Rect) u16 {
        return self.y + self.height;
    }

    pub fn inner(self: Rect, margin: u16) Rect {
        const shrink = margin * 2;
        if (self.width <= shrink or self.height <= shrink) {
            return .{ .x = self.x, .y = self.y, .width = 0, .height = 0 };
        }
        return .{
            .x = self.x + margin,
            .y = self.y + margin,
            .width = self.width - shrink,
            .height = self.height - shrink,
        };
    }

    pub fn contains(self: Rect, point: Point) bool {
        return point.x >= self.x and point.y >= self.y and point.x < self.right() and point.y < self.bottom();
    }

    pub fn intersection(self: Rect, other: Rect) Rect {
        const x0 = if (self.x > other.x) self.x else other.x;
        const y0 = if (self.y > other.y) self.y else other.y;
        const x1 = if (self.right() < other.right()) self.right() else other.right();
        const y1 = if (self.bottom() < other.bottom()) self.bottom() else other.bottom();

        if (x1 <= x0 or y1 <= y0) {
            return .{ .x = x0, .y = y0, .width = 0, .height = 0 };
        }

        return .{ .x = x0, .y = y0, .width = x1 - x0, .height = y1 - y0 };
    }

    pub fn centered(self: Rect, width: u16, height: u16) Rect {
        const w = if (width > self.width) self.width else width;
        const h = if (height > self.height) self.height else height;
        return .{
            .x = self.x + (self.width - w) / 2,
            .y = self.y + (self.height - h) / 2,
            .width = w,
            .height = h,
        };
    }
};

test "rect intersection" {
    const a = Rect{ .x = 0, .y = 0, .width = 10, .height = 10 };
    const b = Rect{ .x = 8, .y = 8, .width = 10, .height = 10 };
    const c = a.intersection(b);
    try std.testing.expectEqual(@as(u16, 8), c.x);
    try std.testing.expectEqual(@as(u16, 8), c.y);
    try std.testing.expectEqual(@as(u16, 2), c.width);
    try std.testing.expectEqual(@as(u16, 2), c.height);
}

const std = @import("std");
