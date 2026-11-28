using System;

namespace AwakeBar.Core;

public readonly record struct Rect(int Left, int Top, int Right, int Bottom)
{
    public int Width => Right - Left;
    public int Height => Bottom - Top;
}

public static class Placement
{
    /// <summary>
    /// Places the flyout beside the taskbar: centred on the anchor, at the bottom unless the taskbar is on top,
    /// and never leaves the screen. All values are physical pixels.
    /// </summary>
    public static Rect Flyout(Rect work, int anchorX, bool openAtTop, int width, int height, int margin)
    {
        width = Math.Min(width, work.Width - 2 * margin);
        height = Math.Min(height, work.Height - 2 * margin);
        var left = anchorX - width / 2;
        left = Math.Clamp(left, work.Left + margin, work.Right - margin - width);
        var top = openAtTop ? work.Top + margin : work.Bottom - margin - height;
        return new Rect(left, top, left + width, top + height);
    }
}
