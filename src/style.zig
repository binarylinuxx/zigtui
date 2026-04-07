const std = @import("std");

pub const Rgb = struct {
    r: u8,
    g: u8,
    b: u8,
};

pub const Color = union(enum) {
    default,
    black,
    red,
    green,
    yellow,
    blue,
    magenta,
    cyan,
    white,
    bright_black,
    bright_red,
    bright_green,
    bright_yellow,
    bright_blue,
    bright_magenta,
    bright_cyan,
    bright_white,
    indexed: u8,
    rgb: Rgb,
};

pub const Modifier = packed struct(u8) {
    bold: bool = false,
    dim: bool = false,
    italic: bool = false,
    underline: bool = false,
    reverse: bool = false,
    blink: bool = false,
    _reserved: u2 = 0,

    pub fn merge(self: Modifier, other: Modifier) Modifier {
        return @bitCast(@as(u8, @bitCast(self)) | @as(u8, @bitCast(other)));
    }
};

pub const Style = struct {
    fg: Color = .default,
    bg: Color = .default,
    modifier: Modifier = .{},

    pub fn patch(base: Style, next: Style) Style {
        return .{
            .fg = if (@as(std.meta.Tag(Color), next.fg) == .default) base.fg else next.fg,
            .bg = if (@as(std.meta.Tag(Color), next.bg) == .default) base.bg else next.bg,
            .modifier = base.modifier.merge(next.modifier),
        };
    }
};
