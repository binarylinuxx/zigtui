const std = @import("std");

pub const Grapheme = struct {
    bytes: []const u8,
    width: u8,
    byte_len: usize,
};

pub fn nextGrapheme(text: []const u8, start: usize) Grapheme {
    if (start >= text.len) {
        return .{ .bytes = text[start..start], .width = 0, .byte_len = 0 };
    }

    const first = decodeCodepoint(text, start);
    var end = start + first.byte_len;
    var width = codepointWidth(first.codepoint);
    if (width == 0 and first.codepoint != '\n') width = 1;

    var join_next = false;
    while (end < text.len) {
        const next = decodeCodepoint(text, end);
        const cp = next.codepoint;

        const attach = join_next or isCombining(cp) or isVariationSelector(cp) or isEmojiModifier(cp) or cp == 0x200D;
        if (!attach) break;

        end += next.byte_len;
        join_next = cp == 0x200D;
        if (join_next and width < 2) width = 2;
    }

    return .{ .bytes = text[start..end], .width = width, .byte_len = end - start };
}

fn decodeCodepoint(text: []const u8, i: usize) struct { codepoint: u21, byte_len: usize } {
    const byte_len = std.unicode.utf8ByteSequenceLength(text[i]) catch return .{ .codepoint = text[i], .byte_len = 1 };
    const end = i + byte_len;
    if (end > text.len) return .{ .codepoint = text[i], .byte_len = 1 };

    const cp = std.unicode.utf8Decode(text[i..end]) catch return .{ .codepoint = text[i], .byte_len = 1 };
    return .{ .codepoint = cp, .byte_len = byte_len };
}

fn codepointWidth(cp: u21) u8 {
    if (cp == '\n') return 0;
    if (cp < 0x20 or (cp >= 0x7F and cp < 0xA0)) return 0;
    if (isCombining(cp) or isVariationSelector(cp)) return 0;
    if (isWide(cp)) return 2;
    return 1;
}

fn isVariationSelector(cp: u21) bool {
    return (cp >= 0xFE00 and cp <= 0xFE0F) or (cp >= 0xE0100 and cp <= 0xE01EF);
}

fn isEmojiModifier(cp: u21) bool {
    return cp >= 0x1F3FB and cp <= 0x1F3FF;
}

fn isCombining(cp: u21) bool {
    return (cp >= 0x0300 and cp <= 0x036F) or
        (cp >= 0x1AB0 and cp <= 0x1AFF) or
        (cp >= 0x1DC0 and cp <= 0x1DFF) or
        (cp >= 0x20D0 and cp <= 0x20FF) or
        (cp >= 0xFE20 and cp <= 0xFE2F);
}

fn isWide(cp: u21) bool {
    return (cp >= 0x1100 and cp <= 0x115F) or
        cp == 0x2329 or
        cp == 0x232A or
        (cp >= 0x2E80 and cp <= 0xA4CF and cp != 0x303F) or
        (cp >= 0xAC00 and cp <= 0xD7A3) or
        (cp >= 0xF900 and cp <= 0xFAFF) or
        (cp >= 0xFE10 and cp <= 0xFE19) or
        (cp >= 0xFE30 and cp <= 0xFE6F) or
        (cp >= 0xFF00 and cp <= 0xFF60) or
        (cp >= 0xFFE0 and cp <= 0xFFE6) or
        (cp >= 0x1F300 and cp <= 0x1FAFF) or
        (cp >= 0x20000 and cp <= 0x3FFFD);
}

test "unicode grapheme width" {
    const g0 = nextGrapheme("a", 0);
    try std.testing.expectEqual(@as(u8, 1), g0.width);

    const g1 = nextGrapheme("中", 0);
    try std.testing.expectEqual(@as(u8, 2), g1.width);

    const g2 = nextGrapheme("e\xCC\x81", 0);
    try std.testing.expectEqual(@as(u8, 1), g2.width);
}
