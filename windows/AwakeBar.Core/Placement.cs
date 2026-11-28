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
    /// Places the flyout in the corner of the work area nearest the click, so it works with the taskbar on any edge
    /// and never leaves the screen. All values are physical pixels.
    /// </summary>
    public static Rect Flyout(Rect work, int clickX, int clickY, int width, int height, int margin)
    {
        width = Math.Min(width, work.Width - 2 * margin);
        height = Math.Min(height, work.Height - 2 * margin);
        var left = clickX - width / 2;
        left = Math.Clamp(left, work.Left + margin, work.Right - margin - width);
        var openAtTop = clickY < work.Top + work.Height / 2;
        var top = openAtTop ? work.Top + margin : work.Bottom - margin - height;
        return new Rect(left, top, left + width, top + height);
    }
}
