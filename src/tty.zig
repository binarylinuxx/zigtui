const builtin = @import("builtin");
const std = @import("std");
const Size = @import("geometry.zig").Size;

pub const RawModeGuard = struct {
    original: ?std.posix.termios,

    pub fn enter() !RawModeGuard {
        if (builtin.os.tag == .windows) {
            return .{ .original = null };
        }

        const fd = std.posix.STDIN_FILENO;
        if (!std.posix.isatty(fd)) {
            return .{ .original = null };
        }

        const original = try std.posix.tcgetattr(fd);
        var raw = original;

        raw.iflag.IXON = false;
        raw.iflag.ICRNL = false;
        raw.lflag.ECHO = false;
        raw.lflag.ICANON = false;
        raw.lflag.ISIG = false;
        raw.cc[@intFromEnum(std.posix.V.MIN)] = 0;
        raw.cc[@intFromEnum(std.posix.V.TIME)] = 0;

        try std.posix.tcsetattr(fd, .NOW, raw);
        return .{ .original = original };
    }

    pub fn leave(self: RawModeGuard) void {
        if (builtin.os.tag == .windows) return;
        if (self.original) |term| {
            std.posix.tcsetattr(std.posix.STDIN_FILENO, .NOW, term) catch {};
        }
    }
};

pub fn enterAltScreen(writer: anytype) !void {
    try writer.writeAll("\x1b[?1049h\x1b[2J\x1b[H\x1b[?25l");
}

pub fn leaveAltScreen(writer: anytype) !void {
    try writer.writeAll("\x1b[0m\x1b[?25h\x1b[2J\x1b[H\x1b[?1049l");
}

pub fn terminalSize() Size {
    if (builtin.os.tag == .windows) {
        return .{ .width = 80, .height = 25 };
    }

    var winsize: std.posix.winsize = .{ .row = 0, .col = 0, .xpixel = 0, .ypixel = 0 };
    const err = std.posix.system.ioctl(std.posix.STDOUT_FILENO, std.posix.T.IOCGWINSZ, @intFromPtr(&winsize));
    if (std.posix.errno(err) == .SUCCESS and winsize.col > 0 and winsize.row > 0) {
        return .{ .width = winsize.col, .height = winsize.row };
    }

    return .{ .width = 80, .height = 25 };
}
