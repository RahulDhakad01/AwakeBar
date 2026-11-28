using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using Forms = System.Windows.Forms;

namespace AwakeBar.App;

internal sealed class TrayIcon : IDisposable
{
    private readonly Forms.NotifyIcon _icon = new();
    private readonly Forms.ToolStripMenuItem _toggle;
    private IntPtr _handle;
    private bool? _drawnAwake;

    public TrayIcon(Action open, Action toggle, Action quit)
    {
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add("Open AwakeBar", null, (_, _) => open());
        _toggle = new Forms.ToolStripMenuItem("Keep PC awake", null, (_, _) => toggle());
        menu.Items.Add(_toggle);
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add("Quit", null, (_, _) => quit());
        _icon.ContextMenuStrip = menu;
        _icon.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) open(); };
    }

    public void Update(bool awake, string? remaining)
    {
        _toggle.Checked = awake;
        var text = !awake ? "AwakeBar: off" : remaining is null ? "AwakeBar: keeping this PC awake" : $"AwakeBar: awake, {remaining}";
        _icon.Text = text.Length > 63 ? text[..63] : text;
        if (_drawnAwake != awake) Draw(awake);
        _icon.Visible = true;
    }

    public void Tip(string title, string text) => _icon.ShowBalloonTip(6000, title, text, Forms.ToolTipIcon.None);

    private void Draw(bool awake)
    {
        var size = Forms.SystemInformation.SmallIconSize.Width * 2;
        using var bitmap = new Bitmap(size, size);
        using (var g = Graphics.FromImage(bitmap))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.ScaleTransform(size / 32f, size / 32f);
            // A filled, coloured badge reads on both light and dark taskbars.
            using var back = new SolidBrush(awake ? Color.FromArgb(108, 72, 214) : Color.FromArgb(96, 104, 118));
            g.FillEllipse(back, 0, 0, 31, 31);
            using var white = new SolidBrush(Color.White);
            using var pen = new Pen(Color.White, 2.4f) { StartCap = LineCap.Round, EndCap = LineCap.Round };
            g.FillPie(white, 7, 5, 16, 20, 0, 180);
            g.DrawArc(pen, 19, 15, 8, 7, 270, 180);
            g.DrawLine(pen, 7, 27, 23, 27);
            if (awake)
            {
                g.DrawLine(pen, 12, 6, 12, 11);
                g.DrawLine(pen, 18, 6, 18, 11);
            }
        }
        var old = _handle;
        _handle = bitmap.GetHicon();
        _icon.Icon = Icon.FromHandle(_handle);
        if (old != IntPtr.Zero) Native.DestroyIcon(old);
        _drawnAwake = awake;
    }

    public void Dispose()
    {
        _icon.Visible = false;
        _icon.Dispose();
        if (_handle != IntPtr.Zero) Native.DestroyIcon(_handle);
    }
}
