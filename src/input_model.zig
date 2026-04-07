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
        if (self.cursor > 0) self.cursor -= 1;
    }

    pub fn moveRight(self: *InputModel) void {
        if (self.cursor < self.len) self.cursor += 1;
    }

    pub fn moveHome(self: *InputModel) void {
        self.cursor = 0;
    }

    pub fn moveEnd(self: *InputModel) void {
        self.cursor = self.len;
    }

    pub fn backspace(self: *InputModel) void {
        if (self.cursor == 0 or self.len == 0) return;
        const remove_at = self.cursor - 1;
        if (remove_at + 1 < self.len) {
            std.mem.copyForwards(u8, self.buffer[remove_at .. self.len - 1], self.buffer[remove_at + 1 .. self.len]);
        }
        self.len -= 1;
        self.cursor -= 1;
    }

    pub fn delete(self: *InputModel) void {
        if (self.cursor >= self.len or self.len == 0) return;
        if (self.cursor + 1 < self.len) {
            std.mem.copyForwards(u8, self.buffer[self.cursor .. self.len - 1], self.buffer[self.cursor + 1 .. self.len]);
        }
        self.len -= 1;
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
