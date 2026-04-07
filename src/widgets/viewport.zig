const std = @import("std");
const Frame = @import("../frame.zig").Frame;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Block = @import("block.zig").Block;
const unicode = @import("../unicode.zig");

/// A scrollable viewport over arbitrary text content.
/// Content is a slice of lines ([]const []const u8).
/// Call scroll_up / scroll_down to move the offset.
pub const Viewport = struct {
    lines: []const []const u8,
    /// First visible line (vertical scroll offset).
    offset: usize = 0,
    style: Style = .{},
    block: ?Block = null,
    /// Show a scrollbar on the right edge.
    show_scrollbar: bool = true,
    scrollbar_style: Style = .{ .fg = .bright_black },
    scrollbar_thumb_style: Style = .{ .fg = .white },

    /// Scroll down by `n` lines (clamped).
    pub fn scrollDown(self: *Viewport, n: usize) void {
        self.offset +|= n;
    }

    /// Scroll up by `n` lines (clamped).
    pub fn scrollUp(self: *Viewport, n: usize) void {
        self.offset -|= n;
    }

    pub fn scrollPageDown(self: *Viewport, visible_height: usize) void {
        self.scrollDown(@max(1, visible_height));
    }

    pub fn scrollPageUp(self: *Viewport, visible_height: usize) void {
        self.scrollUp(@max(1, visible_height));
    }

    pub fn scrollTop(self: *Viewport) void {
        self.offset = 0;
    }

    pub fn scrollBottom(self: *Viewport, visible_height: usize) void {
        if (self.lines.len > visible_height) {
            self.offset = self.lines.len - visible_height;
        } else {
            self.offset = 0;
        }
    }

    /// Clamp offset so the last line is always visible.
    pub fn clampOffset(self: *Viewport, visible_height: usize) void {
        const max_offset = if (self.lines.len > visible_height)
            self.lines.len - visible_height
        else
            0;
        if (self.offset > max_offset) self.offset = max_offset;
    }

    pub fn render(self: *Viewport, frame: *Frame, area: Rect) void {
        var inner = area;
        if (self.block) |block| {
            block.render(frame, area);
            inner = block.inner(area);
        }

        if (inner.width == 0 or inner.height == 0) return;

        const view_h = @as(usize, inner.height);
        const view_w = @as(usize, inner.width);

        // Scrollbar takes 1 column on the right when enabled and content overflows.
        const needs_scrollbar = self.show_scrollbar and self.lines.len > view_h;
        const content_w: usize = if (needs_scrollbar and view_w > 1) view_w - 1 else view_w;

        // Clamp offset before render.
        const max_offset: usize = if (self.lines.len > view_h) self.lines.len - view_h else 0;
        const offset = if (self.offset > max_offset) max_offset else self.offset;

        var row: usize = 0;
        while (row < view_h) : (row += 1) {
            const line_idx = offset + row;
            const y = inner.y + @as(u16, @intCast(row));

            if (line_idx < self.lines.len) {
                renderLine(frame, inner.x, y, content_w, self.lines[line_idx], self.style);
            } else {
                // Empty rows below content: fill with spaces.
                var col: usize = 0;
                while (col < content_w) : (col += 1) {
                    frame.buffer.setSymbol(inner.x + @as(u16, @intCast(col)), y, ' ', self.style);
                }
            }
        }

        if (needs_scrollbar) {
            renderScrollbar(
                frame,
                inner.x + @as(u16, @intCast(view_w)) - 1,
                inner.y,
                view_h,
                self.lines.len,
                offset,
                self.scrollbar_style,
                self.scrollbar_thumb_style,
            );
        }
    }
};

fn renderLine(frame: *Frame, x: u16, y: u16, max_cols: usize, line: []const u8, style: Style) void {
    var cursor_col: usize = 0;
    var i: usize = 0;

    while (i < line.len and cursor_col < max_cols) {
        const g = unicode.nextGrapheme(line, i);
        if (g.byte_len == 0) break;
        i += g.byte_len;

        if (g.width == 0) {
            if (cursor_col > 0) {
                frame.buffer.appendCombining(x + @as(u16, @intCast(cursor_col)) - 1, y, g.bytes);
            }
            continue;
        }

        if (cursor_col + g.width > max_cols) break;
        frame.buffer.setText(x + @as(u16, @intCast(cursor_col)), y, g.bytes, g.width, style);
        cursor_col += g.width;
    }

    // Pad remainder with spaces so old content is erased.
    while (cursor_col < max_cols) : (cursor_col += 1) {
        frame.buffer.setSymbol(x + @as(u16, @intCast(cursor_col)), y, ' ', style);
    }
}

fn renderScrollbar(
    frame: *Frame,
    x: u16,
    y: u16,
    view_h: usize,
    total: usize,
    offset: usize,
    track_style: Style,
    thumb_style: Style,
) void {
    // Calculate thumb size and position.
    const thumb_h = @max(1, (view_h * view_h) / total);
    const thumb_pos = (offset * (view_h - thumb_h)) / (total - view_h);

    var row: usize = 0;
    while (row < view_h) : (row += 1) {
        const ry = y + @as(u16, @intCast(row));
        const is_thumb = row >= thumb_pos and row < thumb_pos + thumb_h;
        const style = if (is_thumb) thumb_style else track_style;
        // Use Unicode block chars: thumb = "█", track = "│"
        const glyph: []const u8 = if (is_thumb) "\xe2\x96\x88" else "\xe2\x94\x82";
        frame.buffer.setText(x, ry, glyph, 1, style);
    }
}
