const std = @import("std");
const zt = @import("zigtui");

const FlushingWriter = struct {
    writer: *std.Io.Writer,

    pub fn writeAll(self: FlushingWriter, bytes: []const u8) !void {
        try self.writer.writeAll(bytes);
        try self.writer.flush();
    }
};

pub fn main(init: std.process.Init) !void {
    const allocator = std.heap.page_allocator;
    var output_buffer: [4096]u8 = undefined;
    var output = std.Io.File.stdout().writer(init.io, &output_buffer);
    defer output.interface.flush() catch {};
    const writer = FlushingWriter{ .writer = &output.interface };

    var term = try zt.Terminal(FlushingWriter).init(allocator, writer, 80, 24);
    defer term.deinit();

    var app = App{};
    try term.run(&app, .{ .tick_ms = 120 });
}

const overview_lines = [_][]const u8{
    "zigtui is a composable terminal UI framework for Zig.",
    "",
    "Architecture:",
    "  Buffer    - retained cell grid, unicode-aware",
    "  Frame     - render context passed to widgets",
    "  Layout    - constraint-based split (length/pct/fill)",
    "  Widgets   - Block, Paragraph, List, Viewport",
    "  Backend   - double-buffered ANSI diff renderer",
    "  Terminal  - lifecycle: raw mode, alt screen, event loop",
    "  Event     - keyboard + UTF-8 input parser",
    "  Unicode   - grapheme cluster width detection",
    "",
    "Border styles:",
    "  ascii()   - + - | classic",
    "  plain()   - \xe2\x94\x8c\xe2\x94\x80\xe2\x94\x90\xe2\x94\x82\xe2\x94\x94\xe2\x94\x98 box drawing",
    "  rounded() - \xe2\x95\xad\xe2\x94\x80\xe2\x95\xae\xe2\x94\x82\xe2\x95\xb0\xe2\x95\xaf rounded corners",
    "",
    "Unicode sample:",
    "  Latin:    cafe\xcc\x81  (combining accent)",
    "  CJK:      \xe4\xbd\xa0\xe5\xa5\xbd\xe4\xb8\x96\xe7\x95\x8c",
    "  Emoji:    \xf0\x9f\x91\xa9\xf0\x9f\x8f\xbd\xe2\x80\x8d\xf0\x9f\x92\xbb  \xf0\x9f\xa6\x80  \xf0\x9f\x8c\x8d",
    "",
    "Key bindings:",
    "  PgUp/PgDn - scroll overview by page",
    "  Home/End  - scroll overview top/bottom",
    "  Up/Down   - move list selection",
    "  Left/Right- switch tabs",
    "  type text - input box (insert at cursor)",
    "  Ctrl+A/E  - input home/end",
    "  Ctrl+B/F  - input left/right",
    "  Del/Bksp  - delete/backspace",
    "  Ctrl+S or p- popup toggle",
    "  q / esc   - quit",
    "",
    "Renderer:",
    "  Double-buffer diff: only changed cells are emitted.",
    "  On a static frame the terminal I/O drops to near zero.",
    "",
    "Scroll demo filler:",
    "  line 01",
    "  line 02",
    "  line 03",
    "  line 04",
    "  line 05",
    "  line 06",
    "  line 07",
    "  line 08",
    "  line 09",
    "  line 10",
    "  line 11",
    "  line 12",
    "  line 13",
    "  line 14",
    "  line 15",
    "  line 16",
    "  line 17",
    "  line 18",
    "  line 19",
    "  line 20",
    "  line 21",
    "  line 22",
    "  line 23",
    "  line 24",
    "  line 25",
    "  line 26",
    "  line 27",
    "  line 28",
    "  line 29",
    "  line 30",
    "  line 31",
    "  line 32",
    "  line 33",
    "  line 34",
    "  line 35",
    "  line 36",
    "  line 37",
    "  line 38",
    "  line 39",
    "  line 40",
};

const App = struct {
    selected: usize = 0,
    ticks: u64 = 0,
    vp_offset: usize = 0,
    tab_selected: usize = 0,
    show_popup: bool = false,
    input_buf: [128]u8 = undefined,
    input_len: usize = 0,
    input_cursor: usize = 0,
    cursor_visible: bool = true,
    log_scroll: usize = 0,

    pub fn onEvent(self: *App, ev: zt.event.Event) !bool {
        switch (ev) {
            .tick => {
                self.ticks += 1;
                self.cursor_visible = (self.ticks % 5) < 3;
            },
            .resize => {},
            .key => |k| switch (k) {
                .escape => return false,
                .left => {
                    if (self.tab_selected > 0) self.tab_selected -= 1;
                },
                .right => {
                    if (self.tab_selected < 2) self.tab_selected += 1;
                },
                .up => if (self.selected > 0) {
                    self.selected -= 1;
                },
                .down => {
                    if (self.selected < 3) self.selected += 1;
                },
                .ctrl_up => {
                    if (self.tab_selected == 0) self.vp_offset += 1 else self.log_scroll += 1;
                },
                .ctrl_down => {
                    if (self.tab_selected == 0) self.vp_offset = self.vp_offset -| 1 else self.log_scroll = self.log_scroll -| 1;
                },
                .page_up => {
                    if (self.tab_selected == 0) {
                        self.vp_offset = self.vp_offset -| 10;
                    } else {
                        self.log_scroll = self.log_scroll +| 5;
                    }
                },
                .page_down => {
                    if (self.tab_selected == 0) {
                        self.vp_offset += 10;
                    } else {
                        self.log_scroll = self.log_scroll -| 5;
                    }
                },
                .home => {
                    if (self.tab_selected == 0) self.vp_offset = 0;
                },
                .end => {
                    if (self.tab_selected == 0) self.vp_offset = overview_lines.len;
                    if (self.tab_selected != 0) self.log_scroll = 0;
                },
                .backspace => {
                    var m = self.inputModel();
                    m.backspace();
                    self.saveInputModel(m);
                    self.cursor_visible = true;
                },
                .delete => {
                    var m = self.inputModel();
                    m.delete();
                    self.saveInputModel(m);
                    self.cursor_visible = true;
                },
                .enter => {
                    var m = self.inputModel();
                    m.clear();
                    self.saveInputModel(m);
                    self.cursor_visible = true;
                },
                .char => |c| switch (c) {
                    'q' => return false,
                    'p' => self.show_popup = !self.show_popup,
                    else => {
                        if (c >= 32 and c <= 126 and self.input_len < self.input_buf.len) {
                            var m = self.inputModel();
                            _ = m.insertAscii(@intCast(c));
                            self.saveInputModel(m);
                            self.cursor_visible = true;
                        }
                    },
                },
                .ctrl_char => |c| {
                    if (c == 's') self.show_popup = !self.show_popup;
                    var m = self.inputModel();
                    if (c == 'a') m.moveHome();
                    if (c == 'e') m.moveEnd();
                    if (c == 'b') m.moveLeft();
                    if (c == 'f') m.moveRight();
                    self.saveInputModel(m);
                },
                else => {},
            },
        }
        return true;
    }

    pub fn render(self: *App, frame: *zt.Frame) !void {
        const bg = zt.Style{ .bg = rgb(10, 12, 16) };
        fillArea(frame, frame.area, bg);

        const allocator = std.heap.page_allocator;
        const chunks = try zt.split(
            allocator,
            frame.area,
            .vertical,
            &[_]zt.Constraint{
                .{ .length = 3 },
                .{ .length = 3 },
                .{ .fill = 1 },
                .{ .length = 8 },
                .{ .length = 3 },
            },
        );
        defer allocator.free(chunks);

        var status_buf: [96]u8 = undefined;
        const status = try std.fmt.bufPrint(
            &status_buf,
            "zigtui | ticks:{d} | tab->overview/log | ctrl+s popup | ctrl+a/e,b/f edit | q quit",
            .{self.ticks},
        );

        fillArea(frame, chunks[0], .{ .bg = rgb(18, 24, 32) });
        const header = zt.widgets.Paragraph{
            .text = status,
            .style = .{ .fg = .bright_cyan, .bg = rgb(18, 24, 32), .modifier = .{ .bold = true } },
        };
        frame.renderWidget(header, chunks[0]);

        fillArea(frame, chunks[1], .{ .bg = rgb(14, 18, 24) });
        const tab_titles = [_][]const u8{ "Worldwide", "DM:alice", "DM:bob" };
        const tabs = zt.widgets.Tabs{
            .titles = &tab_titles,
            .selected = self.tab_selected,
            .style = .{ .fg = .bright_black, .bg = rgb(14, 18, 24) },
            .active_style = .{ .fg = .bright_white, .bg = rgb(20, 26, 34), .modifier = .{ .bold = true } },
        };
        frame.renderWidget(tabs, chunks[1]);

        fillArea(frame, chunks[2], .{ .bg = rgb(12, 16, 22) });
        if (self.tab_selected == 0) {
            var vp = zt.widgets.Viewport{
                .lines = &overview_lines,
                .offset = self.vp_offset,
                .style = .{ .fg = .white, .bg = rgb(12, 16, 22) },
                .show_scrollbar = true,
            };
            vp.clampOffset(@as(usize, chunks[2].height));
            self.vp_offset = vp.offset;
            frame.renderWidget(&vp, chunks[2]);
        } else {
            const s0 = [_]zt.text.Span{
                .{ .content = " 12:01:03 ", .style = .{ .fg = .black, .bg = .bright_black } },
                .{ .content = " alice", .style = .{ .fg = .bright_magenta, .modifier = .{ .bold = true } } },
                .{ .content = " > hello from dm", .style = .{ .fg = .bright_white } },
            };
            const s1 = [_]zt.text.Span{
                .{ .content = " 12:01:10 ", .style = .{ .fg = .black, .bg = .bright_black } },
                .{ .content = " you", .style = .{ .fg = .bright_cyan, .modifier = .{ .bold = true } } },
                .{ .content = " > hey, this is styled log view", .style = .{ .fg = .white } },
            };
            const s2 = [_]zt.text.Span{
                .{ .content = " 12:01:14 ", .style = .{ .fg = .black, .bg = .bright_black } },
                .{ .content = " system", .style = .{ .fg = .bright_yellow, .modifier = .{ .bold = true } } },
                .{ .content = " > Ctrl+S toggles popup", .style = .{ .fg = .bright_white } },
            };
            const s3 = [_]zt.text.Span{
                .{ .content = " 12:01:18 ", .style = .{ .fg = .black, .bg = .bright_black } },
                .{ .content = " bob", .style = .{ .fg = .bright_green, .modifier = .{ .bold = true } } },
                .{ .content = " > PgUp/PgDn scrolls this log", .style = .{ .fg = .white } },
            };
            const s4 = [_]zt.text.Span{
                .{ .content = " 12:01:24 ", .style = .{ .fg = .black, .bg = .bright_black } },
                .{ .content = " you", .style = .{ .fg = .bright_cyan, .modifier = .{ .bold = true } } },
                .{ .content = " > this maps to ratatui Line/Span usage", .style = .{ .fg = .bright_white } },
            };
            const lines = [_]zt.text.Line{
                .{ .spans = &s0 }, .{ .spans = &s1 }, .{ .spans = &s2 }, .{ .spans = &s3 }, .{ .spans = &s4 },
                .{ .spans = &s0 }, .{ .spans = &s1 }, .{ .spans = &s2 }, .{ .spans = &s3 }, .{ .spans = &s4 },
                .{ .spans = &s0 }, .{ .spans = &s1 }, .{ .spans = &s2 }, .{ .spans = &s3 }, .{ .spans = &s4 },
            };

            const log = zt.widgets.LogView{
                .lines = &lines,
                .scroll_offset = self.log_scroll,
                .base_style = .{ .bg = rgb(12, 16, 22) },
                .block = .{
                    .title = " [enc] dm:alice ",
                    .title_bottom = " PgUp/PgDn scroll  Ctrl+Up/Down fine ",
                    .border_set = zt.widgets.BorderSet.rounded(),
                    .style = .{ .fg = .bright_black, .bg = rgb(12, 16, 22) },
                },
                .show_scrollbar = true,
            };
            frame.renderWidget(log, chunks[2]);
        }

        fillArea(frame, chunks[3], .{ .bg = rgb(16, 20, 28) });
        const nav_entries = [_]zt.widgets.NavEntry{
            .{ .label = "#worldwide", .active = self.tab_selected == 0, .style = .{ .fg = .bright_white, .bg = rgb(16, 20, 28) } },
            .{ .label = "alice", .active = self.tab_selected == 1, .unread = true, .style = .{ .fg = .bright_magenta, .bg = rgb(16, 20, 28) } },
            .{ .label = "bob", .active = self.tab_selected == 2, .no_key = true, .style = .{ .fg = .bright_green, .bg = rgb(16, 20, 28) } },
            .{ .label = "carol", .active = false, .style = .{ .fg = .bright_cyan, .bg = rgb(16, 20, 28) } },
        };
        const nav = zt.widgets.NavList{
            .title = " online (3)",
            .entries = &nav_entries,
            .style = .{ .fg = .bright_black, .bg = rgb(16, 20, 28) },
        };
        frame.renderWidget(nav, chunks[3]);

        fillArea(frame, chunks[4], .{ .bg = rgb(14, 18, 24) });
        const input = zt.widgets.Input{
            .value = self.input_buf[0..self.input_len],
            .cursor = self.input_cursor,
            .show_cursor = self.cursor_visible,
            .placeholder = "Type here... (Enter clears)",
            .style = .{ .fg = .white, .bg = rgb(14, 18, 24) },
            .placeholder_style = .{ .fg = .bright_black, .bg = rgb(14, 18, 24) },
        };
        frame.renderWidget(input, chunks[4]);

        if (self.show_popup) {
            const popup = zt.widgets.Popup{
                .title = "Popup Demo",
                .text = "Popup works. Press p to close.\nThis is a centered overlay widget.",
                .width = 46,
                .height = 7,
                .style = .{ .fg = .bright_white, .bg = rgb(24, 20, 30) },
                .block_style = .{ .fg = .bright_cyan },
            };
            frame.renderWidget(popup, frame.area);
        }
    }

    fn inputModel(self: *App) zt.InputModel {
        var m = zt.InputModel.init(&self.input_buf);
        m.len = self.input_len;
        m.cursor = self.input_cursor;
        return m;
    }

    fn saveInputModel(self: *App, m: zt.InputModel) void {
        self.input_len = m.len;
        self.input_cursor = m.cursor;
    }
};

fn fillArea(frame: *zt.Frame, area: zt.Rect, style: zt.Style) void {
    var y: u16 = area.y;
    while (y < area.y + area.height) : (y += 1) {
        var x: u16 = area.x;
        while (x < area.x + area.width) : (x += 1) {
            frame.buffer.setSymbol(x, y, ' ', style);
        }
    }
}

fn rgb(r: u8, g: u8, b: u8) zt.Color {
    return .{ .rgb = .{ .r = r, .g = g, .b = b } };
}
