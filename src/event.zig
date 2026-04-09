const Size = @import("geometry.zig").Size;
const std = @import("std");

pub const Key = union(enum) {
    char: u21,
    ctrl_char: u8,
    enter,
    tab,
    backspace,
    delete,
    escape,
    up,
    down,
    left,
    right,
    home,
    end,
    page_up,
    page_down,
    ctrl_up,
    ctrl_down,
    ctrl_left,
    ctrl_right,
};

pub const Event = union(enum) {
    key: Key,
    tick,
    resize: Size,
};

pub const Parser = struct {
    state: State = .idle,
    utf8_buf: [4]u8 = undefined,
    utf8_len: u8 = 0,
    utf8_filled: u8 = 0,
    csi_buf: [16]u8 = undefined,
    csi_len: u8 = 0,

    const State = enum {
        idle,
        esc,
        csi,
    };

    pub fn feed(self: *Parser, byte: u8) ?Event {
        switch (self.state) {
            .idle => switch (byte) {
                0x1b => {
                    self.state = .esc;
                    return null;
                },
                '\r', '\n' => return .{ .key = .enter },
                '\t' => return .{ .key = .tab },
                0x7f => return .{ .key = .backspace },
                else => {
                    if (byte > 0 and byte <= 26 and byte != '\t' and byte != '\n' and byte != '\r') {
                        return .{ .key = .{ .ctrl_char = @as(u8, 'a') + byte - 1 } };
                    }
                    return self.feedUtf8(byte);
                },
            },
            .esc => {
                if (byte == '[') {
                    self.state = .csi;
                    self.csi_len = 0;
                    return null;
                }
                self.state = .idle;
                return .{ .key = .escape };
            },
            .csi => {
                // Collect parameter bytes until final CSI terminator.
                if ((byte >= '0' and byte <= '9') or byte == ';') {
                    if (self.csi_len < self.csi_buf.len) {
                        self.csi_buf[self.csi_len] = byte;
                        self.csi_len += 1;
                    }
                    return null;
                }

                self.state = .idle;
                return switch (byte) {
                    'A' => parseDirectional(self, 'A'),
                    'B' => parseDirectional(self, 'B'),
                    'C' => parseDirectional(self, 'C'),
                    'D' => parseDirectional(self, 'D'),
                    'H' => .{ .key = .home },
                    'F' => .{ .key = .end },
                    '~' => parseTildeSequence(self),
                    else => .{ .key = .escape },
                };
            },
        }
    }

    fn parseTildeSequence(self: *Parser) Event {
        const code = firstParam(self.csi_buf[0..self.csi_len]);
        return switch (code) {
            3 => .{ .key = .delete },
            1, 7 => .{ .key = .home },
            4, 8 => .{ .key = .end },
            5 => .{ .key = .page_up },
            6 => .{ .key = .page_down },
            else => .{ .key = .escape },
        };
    }

    fn parseDirectional(self: *Parser, final: u8) Event {
        const mod = secondParam(self.csi_buf[0..self.csi_len]);
        if (mod == 5) {
            return switch (final) {
                'A' => .{ .key = .ctrl_up },
                'B' => .{ .key = .ctrl_down },
                'C' => .{ .key = .ctrl_right },
                'D' => .{ .key = .ctrl_left },
                else => .{ .key = .escape },
            };
        }
        return switch (final) {
            'A' => .{ .key = .up },
            'B' => .{ .key = .down },
            'C' => .{ .key = .right },
            'D' => .{ .key = .left },
            else => .{ .key = .escape },
        };
    }

    fn firstParam(bytes: []const u8) u16 {
        var value: u16 = 0;
        var found = false;
        for (bytes) |b| {
            if (b == ';') break;
            if (b < '0' or b > '9') break;
            found = true;
            value = value * 10 + (b - '0');
        }
        if (!found) return 0;
        return value;
    }

    fn secondParam(bytes: []const u8) u16 {
        var seen_sep = false;
        var value: u16 = 0;
        var found = false;
        for (bytes) |b| {
            if (b == ';') {
                if (!seen_sep) {
                    seen_sep = true;
                    continue;
                }
                break;
            }
            if (!seen_sep) continue;
            if (b < '0' or b > '9') break;
            found = true;
            value = value * 10 + (b - '0');
        }
        if (!found) return 0;
        return value;
    }

    fn feedUtf8(self: *Parser, byte: u8) ?Event {
        if (self.utf8_len == 0) {
            const expect = std.unicode.utf8ByteSequenceLength(byte) catch {
                return .{ .key = .{ .char = byte } };
            };

            self.utf8_buf[0] = byte;
            self.utf8_len = @intCast(expect);
            self.utf8_filled = 1;
            if (expect == 1) {
                self.utf8_len = 0;
                self.utf8_filled = 0;
                return .{ .key = .{ .char = byte } };
            }
            return null;
        }

        const filled = self.utf8_filled;
        self.utf8_buf[filled] = byte;
        self.utf8_filled += 1;
        const done = filled + 1 == self.utf8_len;
        if (!done) return null;

        const cp = std.unicode.utf8Decode(self.utf8_buf[0..self.utf8_len]) catch {
            self.utf8_len = 0;
            self.utf8_filled = 0;
            return .{ .key = .{ .char = byte } };
        };
        self.utf8_len = 0;
        self.utf8_filled = 0;
        return .{ .key = .{ .char = cp } };
    }
};

/// Poll stdin with a timeout. Reads bytes one at a time and feeds them to the
/// parser until a complete event is produced or stdin is empty.
///
/// Strategy:
///   1. Block up to `timeout_ms` for the first byte.
///   2. Once we have bytes and the parser is mid-sequence (state != idle or
///      utf8 in progress), poll with 0ms timeout and keep draining.
///   3. Return the first complete event, or null on timeout.
pub fn pollInput(parser: *Parser, timeout_ms: i32) !?Event {
    var fds = [_]std.posix.pollfd{.{
        .fd = std.posix.STDIN_FILENO,
        .events = std.posix.POLL.IN,
        .revents = 0,
    }};

    const first_ready = std.posix.poll(&fds, timeout_ms) catch return null;
    if (first_ready == 0) return null;

    const continuation_ms: i32 = 25;

    while (true) {
        var buf: [64]u8 = undefined;
        const n = std.posix.read(std.posix.STDIN_FILENO, &buf) catch return null;
        if (n <= 0) return null;

        var i: usize = 0;
        while (i < n) : (i += 1) {
            if (parser.feed(buf[i])) |ev| return ev;
        }

        fds[0].revents = 0;
        const more = std.posix.poll(&fds, continuation_ms) catch return null;
        if (more == 0) {
            if (parser.state == .esc or parser.state == .csi) {
                parser.state = .idle;
                return .{ .key = .escape };
            }
            if (parser.utf8_len > 0) {
                parser.utf8_len = 0;
                parser.utf8_filled = 0;
            }
            return null;
        }
    }
}

test "parser handles home/end and paging CSI" {
    var p = Parser{};

    // restart parser for full sequences
    p = .{};
    _ = p.feed(0x1b);
    _ = p.feed('[');
    _ = p.feed('5');
    const ev_up = p.feed('~').?;
    try expectKeyTag(ev_up, .page_up);

    p = .{};
    _ = p.feed(0x1b);
    _ = p.feed('[');
    _ = p.feed('6');
    const ev_down = p.feed('~').?;
    try expectKeyTag(ev_down, .page_down);

    p = .{};
    _ = p.feed(0x1b);
    _ = p.feed('[');
    _ = p.feed('3');
    const ev_del = p.feed('~').?;
    try expectKeyTag(ev_del, .delete);

    p = .{};
    _ = p.feed(0x1b);
    _ = p.feed('[');
    const ev_home = p.feed('H').?;
    try expectKeyTag(ev_home, .home);

    p = .{};
    _ = p.feed(0x1b);
    _ = p.feed('[');
    const ev_end = p.feed('F').?;
    try expectKeyTag(ev_end, .end);
}

test "parser handles ctrl chars" {
    var p = Parser{};
    const ev = p.feed(0x13).?; // ctrl+s
    switch (ev) {
        .key => |k| switch (k) {
            .ctrl_char => |c| try std.testing.expectEqual(@as(u8, 's'), c),
            else => try std.testing.expect(false),
        },
        else => try std.testing.expect(false),
    }
}

test "parser handles ctrl+arrow CSI" {
    var p = Parser{};
    _ = p.feed(0x1b);
    _ = p.feed('[');
    _ = p.feed('1');
    _ = p.feed(';');
    _ = p.feed('5');
    const ev = p.feed('A').?;
    try expectKeyTag(ev, .ctrl_up);
}

fn expectKeyTag(ev: Event, expected: std.meta.Tag(Key)) !void {
    switch (ev) {
        .key => |k| try std.testing.expect(std.meta.activeTag(k) == expected),
        else => try std.testing.expect(false),
    }
}
