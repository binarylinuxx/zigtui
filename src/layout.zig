const std = @import("std");
const Rect = @import("geometry.zig").Rect;

pub const Direction = enum {
    horizontal,
    vertical,
};

pub const Constraint = union(enum) {
    length: u16,
    percentage: u8,
    fill: u16,
};

pub fn split(
    allocator: std.mem.Allocator,
    area: Rect,
    direction: Direction,
    constraints: []const Constraint,
) ![]Rect {
    const out = try allocator.alloc(Rect, constraints.len);
    var assigned: usize = 0;
    var total_fill: u32 = 0;

    const span: u16 = switch (direction) {
        .horizontal => area.width,
        .vertical => area.height,
    };

    for (constraints) |c| {
        switch (c) {
            .length => |value| assigned += value,
            .percentage => |value| assigned += (@as(usize, span) * value) / 100,
            .fill => |weight| total_fill += weight,
        }
    }

    var remaining: usize = if (assigned >= span) 0 else @as(usize, span) - assigned;
    var cursor_x = area.x;
    var cursor_y = area.y;

    for (constraints, 0..) |c, i| {
        var chunk: u16 = 0;
        switch (c) {
            .length => |value| chunk = value,
            .percentage => |value| chunk = @intCast((@as(usize, span) * value) / 100),
            .fill => |weight| {
                if (total_fill == 0) {
                    chunk = 0;
                } else {
                    chunk = @intCast((remaining * weight) / total_fill);
                }
            },
        }

        if (i == constraints.len - 1) {
            const consumed = switch (direction) {
                .horizontal => cursor_x - area.x,
                .vertical => cursor_y - area.y,
            };
            chunk = span - consumed;
        }

        out[i] = switch (direction) {
            .horizontal => .{ .x = cursor_x, .y = area.y, .width = chunk, .height = area.height },
            .vertical => .{ .x = area.x, .y = cursor_y, .width = area.width, .height = chunk },
        };

        switch (direction) {
            .horizontal => cursor_x += chunk,
            .vertical => cursor_y += chunk,
        }

        if (remaining >= chunk) remaining -= chunk else remaining = 0;
    }

    return out;
}

test "split horizontal" {
    const area = Rect{ .x = 0, .y = 0, .width = 100, .height = 10 };
    const constraints = [_]Constraint{ .{ .length = 20 }, .{ .percentage = 50 }, .{ .fill = 1 } };
    const chunks = try split(std.testing.allocator, area, .horizontal, &constraints);
    defer std.testing.allocator.free(chunks);

    try std.testing.expectEqual(@as(u16, 20), chunks[0].width);
    try std.testing.expectEqual(@as(u16, 50), chunks[1].width);
    try std.testing.expectEqual(@as(u16, 30), chunks[2].width);
}
