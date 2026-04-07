const Frame = @import("../frame.zig").Frame;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const unicode = @import("../unicode.zig");
const text = @import("../text.zig");
const Block = @import("block.zig").Block;

pub const LogView = struct {
    lines: []const text.Line,
    /// Offset from bottom, similar to chat viewers. 0 means at bottom.
    scroll_offset: usize = 0,
    base_style: Style = .{},
    block: ?Block = null,
    show_scrollbar: bool = true,
    scrollbar_style: Style = .{ .fg = .bright_black },
    scrollbar_thumb_style: Style = .{ .fg = .white },

    pub fn render(self: LogView, frame: *Frame, area: Rect) void {
        var inner = area;
        if (self.block) |b| {
            b.render(frame, area);
            inner = b.inner(area);
        }
        if (inner.width == 0 or inner.height == 0) return;

        const view_h: usize = inner.height;
        const view_w: usize = inner.width;
        const total_rows = totalWrappedRows(self.lines, view_w);
        const needs_scrollbar = self.show_scrollbar and total_rows > view_h;
        const content_w: usize = if (needs_scrollbar and view_w > 1) view_w - 1 else view_w;

        const total_rows_content = totalWrappedRows(self.lines, content_w);
        const max_start = total_rows_content -| view_h;
        const start = max_start -| @min(self.scroll_offset, max_start);
        const end = start + view_h;

        var out_row: usize = 0;
        var visual_row: usize = 0;
        for (self.lines) |line| {
            const rows = wrappedRowCount(line, content_w);
            var sub: usize = 0;
            while (sub < rows) : (sub += 1) {
                if (visual_row >= start and visual_row < end) {
                    const y = inner.y + @as(u16, @intCast(out_row));
                    renderWrappedStyledRow(frame, inner.x, y, content_w, line, sub, self.base_style);
                    out_row += 1;
                    if (out_row >= view_h) break;
                }
                visual_row += 1;
            }
            if (out_row >= view_h) break;
        }

        while (out_row < view_h) : (out_row += 1) {
            const y = inner.y + @as(u16, @intCast(out_row));
            fillSpaces(frame, inner.x, y, content_w, self.base_style);
        }

        if (needs_scrollbar) {
            renderScrollbar(
                frame,
                inner.x + @as(u16, @intCast(view_w)) - 1,
                inner.y,
                view_h,
                total_rows_content,
                start,
                self.scrollbar_style,
                self.scrollbar_thumb_style,
            );
        }
    }
};

fn totalWrappedRows(lines: []const text.Line, max_cols: usize) usize {
    var total: usize = 0;
    for (lines) |line| total += wrappedRowCount(line, max_cols);
    return total;
}

fn wrappedRowCount(line: text.Line, max_cols: usize) usize {
    if (max_cols == 0) return 0;

    var rows: usize = 1;
    var col: usize = 0;
    for (line.spans) |span| {
        var i: usize = 0;
        while (i < span.content.len) {
            const g = unicode.nextGrapheme(span.content, i);
            if (g.byte_len == 0) break;
            i += g.byte_len;
            if (g.width == 0) continue;
            if (col + g.width > max_cols) {
                rows += 1;
                col = 0;
            }
            col += g.width;
        }
    }
    return rows;
}

fn renderWrappedStyledRow(frame: *Frame, x: u16, y: u16, max_cols: usize, line: text.Line, row_idx: usize, base_style: Style) void {
    if (max_cols == 0) return;

    const seg_start = row_idx * max_cols;
    const seg_end = seg_start + max_cols;

    var global_col: usize = 0;
    var written_until: usize = 0;

    outer: for (line.spans) |span| {
        var i: usize = 0;
        const style = base_style.patch(span.style);
        while (i < span.content.len) {
            const g = unicode.nextGrapheme(span.content, i);
            if (g.byte_len == 0) break;
            i += g.byte_len;

            if (g.width == 0) {
                if (global_col > seg_start and global_col <= seg_end) {
                    const local = global_col - seg_start;
                    if (local > 0 and local <= max_cols) {
                        frame.buffer.appendCombining(x + @as(u16, @intCast(local - 1)), y, g.bytes);
                    }
                }
                continue;
            }

            if (global_col + g.width <= seg_start) {
                global_col += g.width;
                continue;
            }
            if (global_col >= seg_end) break :outer;
            if (global_col < seg_start and global_col + g.width > seg_start) {
                global_col += g.width;
                continue;
            }
            if (global_col + g.width > seg_end) break :outer;

            const local = global_col - seg_start;
            frame.buffer.setText(x + @as(u16, @intCast(local)), y, g.bytes, g.width, style);
            const end_local = local + g.width;
            if (end_local > written_until) written_until = end_local;
            global_col += g.width;
        }
    }

    var c = written_until;
    while (c < max_cols) : (c += 1) {
        frame.buffer.setSymbol(x + @as(u16, @intCast(c)), y, ' ', base_style);
    }
}

fn fillSpaces(frame: *Frame, x: u16, y: u16, cols: usize, style: Style) void {
    var i: usize = 0;
    while (i < cols) : (i += 1) {
        frame.buffer.setSymbol(x + @as(u16, @intCast(i)), y, ' ', style);
    }
}

fn renderScrollbar(
    frame: *Frame,
    x: u16,
    y: u16,
    view_h: usize,
    total: usize,
    start: usize,
    track_style: Style,
    thumb_style: Style,
) void {
    const max_start = total - view_h;
    const thumb_h = @max(1, (view_h * view_h) / total);
    const thumb_pos = if (max_start == 0) 0 else (start * (view_h - thumb_h)) / max_start;

    var row: usize = 0;
    while (row < view_h) : (row += 1) {
        const ry = y + @as(u16, @intCast(row));
        const is_thumb = row >= thumb_pos and row < thumb_pos + thumb_h;
        const style = if (is_thumb) thumb_style else track_style;
        const glyph: []const u8 = if (is_thumb) "\xe2\x96\x88" else "\xe2\x94\x82";
        frame.buffer.setText(x, ry, glyph, 1, style);
    }
}
