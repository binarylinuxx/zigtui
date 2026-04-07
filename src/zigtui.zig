pub const geometry = @import("geometry.zig");
pub const style = @import("style.zig");
pub const text = @import("text.zig");
pub const unicode = @import("unicode.zig");
pub const buffer = @import("buffer.zig");
pub const input_model = @import("input_model.zig");
pub const layout = @import("layout.zig");
pub const frame = @import("frame.zig");
pub const terminal = @import("terminal.zig");
pub const tty = @import("tty.zig");
pub const event = @import("event.zig");
pub const widgets = @import("widgets/widgets.zig");

pub const Rect = geometry.Rect;
pub const Size = geometry.Size;
pub const Point = geometry.Point;

pub const Style = style.Style;
pub const Color = style.Color;
pub const Modifier = style.Modifier;

pub const Buffer = buffer.Buffer;
pub const Cell = buffer.Cell;
pub const InputModel = input_model.InputModel;

pub const Direction = layout.Direction;
pub const Constraint = layout.Constraint;
pub const split = layout.split;

pub const Frame = frame.Frame;
pub const Terminal = terminal.Terminal;
pub const Viewport = widgets.Viewport;
pub const Tabs = widgets.Tabs;
pub const Input = widgets.Input;
pub const Popup = widgets.Popup;
pub const LogView = widgets.LogView;
pub const NavList = widgets.NavList;
pub const NavEntry = widgets.NavEntry;

test {
    _ = @import("geometry.zig");
    _ = @import("style.zig");
    _ = @import("buffer.zig");
    _ = @import("input_model.zig");
    _ = @import("unicode.zig");
    _ = @import("layout.zig");
    _ = @import("frame.zig");
    _ = @import("terminal.zig");
    _ = @import("tty.zig");
    _ = @import("event.zig");
    _ = @import("widgets/widgets.zig");
}
