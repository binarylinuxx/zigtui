const std = @import("std");

pub const InputModel = struct {
    buffer: []u8,
    len: usize = 0,
    cursor: usize = 0,

    pub fn init(buffer: []u8) InputModel {
        return .{ .buffer = buffer };
    }

    pub fn slice(self: *const InputModel) []const u8 {
        return self.buffer[0..self.len];
    }

    pub fn clear(self: *InputModel) void {
        self.len = 0;
        self.cursor = 0;
    }

    pub fn moveLeft(self: *InputModel) void {
        if (self.cursor > 0) {
            self.cursor -= self.utf8CharLenBack(self.cursor);
        }
    }

    pub fn moveRight(self: *InputModel) void {
        if (self.cursor < self.len) {
            self.cursor += self.utf8CharLenForward(self.cursor);
        }
    }

    pub fn moveHome(self: *InputModel) void {
        self.cursor = 0;
    }

    pub fn moveEnd(self: *InputModel) void {
        self.cursor = self.len;
    }

    pub fn backspace(self: *InputModel) void {
        if (self.cursor == 0 or self.len == 0) return;
        const byte_len = self.utf8CharLenBack(self.cursor);
        const remove_at = self.cursor - byte_len;
        if (remove_at + byte_len < self.len) {
            std.mem.copyForwards(u8, self.buffer[remove_at .. self.len - byte_len], self.buffer[self.cursor..self.len]);
        }
        self.len -= byte_len;
        self.cursor -= byte_len;
    }

    pub fn delete(self: *InputModel) void {
        if (self.cursor >= self.len or self.len == 0) return;
        const byte_len = self.utf8CharLenForward(self.cursor);
        if (self.cursor + byte_len < self.len) {
            std.mem.copyForwards(u8, self.buffer[self.cursor .. self.len - byte_len], self.buffer[self.cursor + byte_len .. self.len]);
        }
        self.len -= byte_len;
    }

    fn utf8CharLenBack(self: *const InputModel, pos: usize) usize {
        if (pos == 0) return 0;
        const b = self.buffer[pos - 1];
        if ((b & 0x80) == 0) return 1;
        if ((b & 0xE0) == 0xC0) return 2;
        if ((b & 0xF0) == 0xE0) return 3;
        if ((b & 0xF8) == 0xF0) return 4;
        return 1;
    }

    fn utf8CharLenForward(self: *const InputModel, pos: usize) usize {
        if (pos >= self.len) return 0;
        const b = self.buffer[pos];
        if ((b & 0x80) == 0) return 1;
        if ((b & 0xE0) == 0xC0) return 2;
        if ((b & 0xF0) == 0xE0) return 3;
        if ((b & 0xF8) == 0xF0) return 4;
        return 1;
    }

    pub fn insertAscii(self: *InputModel, c: u8) bool {
        if (self.len >= self.buffer.len) return false;
        if (self.cursor < self.len) {
            std.mem.copyBackwards(u8, self.buffer[self.cursor + 1 .. self.len + 1], self.buffer[self.cursor..self.len]);
        }
        self.buffer[self.cursor] = c;
        self.len += 1;
        self.cursor += 1;
        return true;
    }

    pub fn insertUtf8(self: *InputModel, cp: u21) bool {
        var buf: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(@intCast(cp), &buf) catch return false;
        if (self.len + n > self.buffer.len) return false;
        if (self.cursor < self.len) {
            std.mem.copyBackwards(u8, self.buffer[self.cursor + n .. self.len + n], self.buffer[self.cursor..self.len]);
        }
        @memcpy(self.buffer[self.cursor .. self.cursor + n], buf[0..n]);
        self.len += n;
        self.cursor += n;
        return true;
    }
};

test "input model edit ops" {
    var storage: [16]u8 = undefined;
    var m = InputModel.init(&storage);
    try std.testing.expect(m.insertAscii('a'));
    try std.testing.expect(m.insertAscii('b'));
    try std.testing.expect(m.insertAscii('c'));
    m.moveLeft();
    _ = m.insertAscii('X');
    try std.testing.expectEqualStrings("abXc", m.slice());
    m.backspace();
    try std.testing.expectEqualStrings("abc", m.slice());
    m.moveHome();
    m.delete();
    try std.testing.expectEqualStrings("bc", m.slice());
}
