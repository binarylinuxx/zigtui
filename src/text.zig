const std = @import("std");
const Style = @import("style.zig").Style;
const unicode = @import("unicode.zig");

pub const Span = struct {
    content: []const u8,
    style: Style = .{},
};

pub const Line = struct {
    spans: []const Span,
};

pub fn ellipsizeAscii(input: []const u8, max_cols: usize, out: []u8) []const u8 {
    if (max_cols == 0 or out.len == 0) return out[0..0];

    var cols: usize = 0;
    var i: usize = 0;
    while (i < input.len) {
        const g = unicode.nextGrapheme(input, i);
        if (g.byte_len == 0) break;
        if (cols + g.width > max_cols) break;
        cols += g.width;
        i += g.byte_len;
    }

    if (i == input.len) {
        const n = @min(input.len, out.len);
        std.mem.copyForwards(u8, out[0..n], input[0..n]);
        return out[0..n];
    }

    if (max_cols <= 3) {
        const dot_count = @min(max_cols, out.len);
        @memset(out[0..dot_count], '.');
        return out[0..dot_count];
    }

    const keep_cols = max_cols - 3;
    cols = 0;
    i = 0;
    var bytes: usize = 0;
    while (i < input.len) {
        const g = unicode.nextGrapheme(input, i);
        if (g.byte_len == 0) break;
        if (cols + g.width > keep_cols) break;
        cols += g.width;
        i += g.byte_len;
        bytes += g.byte_len;
    }

    const prefix_n = @min(bytes, out.len);
    std.mem.copyForwards(u8, out[0..prefix_n], input[0..prefix_n]);
    var at = prefix_n;
    var d: usize = 0;
    while (d < 3 and at < out.len) : (d += 1) {
        out[at] = '.';
        at += 1;
    }
    return out[0..at];
}

test "ellipsize ascii" {
    var buf: [16]u8 = undefined;
    const out = ellipsizeAscii("hello world", 8, &buf);
    try std.testing.expect(std.mem.eql(u8, out, "hello..."));
}
