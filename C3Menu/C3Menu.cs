// C3 mod menu window for One Armed Robber.
// Talks to the OARModMenu Lua mod through two small text files in its own folder:
//   c3_cmd.txt     commands from this window to the game (appended lines)
//   c3_status.txt  state written by the game every half second
// Written for C# 5 so Windows' built-in .NET Framework compiler (csc.exe) can build it.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace C3
{
    static class Theme
    {
        public static readonly Color Bg = Color.FromArgb(12, 12, 12);
        public static readonly Color Panel = Color.FromArgb(22, 22, 24);
        public static readonly Color PanelHover = Color.FromArgb(34, 34, 38);
        public static readonly Color Text = Color.FromArgb(225, 225, 225);
        public static readonly Color Dim = Color.FromArgb(130, 130, 135);
        public static readonly Color Red = Color.FromArgb(255, 42, 64);
        public static readonly Color Pink = Color.FromArgb(255, 107, 122);
        public static readonly Color DarkRed = Color.FromArgb(122, 0, 16);
        public static readonly Color Green = Color.FromArgb(70, 210, 120);
        public static Font Ui(float size, FontStyle style) { return new Font("Segoe UI", size, style); }
        public static Font Mono(float size) { return new Font("Consolas", size, FontStyle.Bold); }
    }

    // Banner: the C3 logo drawn with a left-to-right red gradient.
    class Banner : Control
    {
        static readonly string[] Art = {
            "     ___________",
            "    / ____/__  /",
            "   / /     /_ <",
            "  / /___ ___/ /",
            "  \\____//____/"
        };
        public Banner()
        {
            DoubleBuffered = true;
            Height = 132;
            BackColor = Theme.Bg;
        }
        static Color Lerp(Color a, Color b, float t)
        {
            return Color.FromArgb((int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t));
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            e.Graphics.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
            using (Font f = Theme.Mono(13f))
            {
                SizeF ch = e.Graphics.MeasureString("M", f, PointF.Empty, StringFormat.GenericTypographic);
                int width = 0;
                foreach (string l in Art) width = Math.Max(width, l.Length);
                float x0 = (Width - ch.Width * width) / 2f;
                float y = 8;
                foreach (string line in Art)
                {
                    for (int i = 0; i < line.Length; i++)
                    {
                        if (line[i] == ' ') continue;
                        float t = width > 1 ? (float)i / (width - 1) : 0f;
                        Color c = t <= 0.5f ? Lerp(Theme.Pink, Theme.Red, t / 0.5f) : Lerp(Theme.Red, Theme.DarkRed, (t - 0.5f) / 0.5f);
                        using (SolidBrush b = new SolidBrush(c))
                            e.Graphics.DrawString(line[i].ToString(), f, b, x0 + i * ch.Width, y, StringFormat.GenericTypographic);
                    }
                    y += ch.Height + 1;
                }
            }
        }
    }

    // Flat dark button. Toggle buttons light up red when on.
    class FlatBtn : Button
    {
        public bool IsToggle;
        bool on;
        public bool On { get { return on; } set { on = value; Restyle(); } }
        public FlatBtn(string text, bool toggle)
        {
            Text = text;
            IsToggle = toggle;
            FlatStyle = FlatStyle.Flat;
            FlatAppearance.BorderSize = 1;
            Font = Theme.Ui(9f, FontStyle.Bold);
            Height = 38;
            Cursor = Cursors.Hand;
            Margin = new Padding(4);
            Restyle();
        }
        void Restyle()
        {
            BackColor = on ? Theme.DarkRed : Theme.Panel;
            ForeColor = on ? Color.White : Theme.Text;
            FlatAppearance.BorderColor = on ? Theme.Red : Color.FromArgb(48, 48, 52);
            FlatAppearance.MouseOverBackColor = on ? Color.FromArgb(150, 10, 28) : Theme.PanelHover;
            FlatAppearance.MouseDownBackColor = Theme.Red;
        }
    }

    class MenuForm : Form
    {
        [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hWnd, int id, uint mods, uint vk);
        [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hWnd, int id);
        [DllImport("user32.dll")] static extern bool ReleaseCapture();
        [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, int w, int l);
        const int WM_HOTKEY = 0x0312, VK_INSERT = 0x2D, HOTKEY_ID = 0xC3;

        readonly string dir;
        readonly string cmdPath, statusPath, windowBeatPath;
        readonly Label connLabel = new Label();
        readonly Label hostLabel = new Label();
        readonly TextBox logBox = new TextBox();
        readonly FlatBtn noclipBtn = new FlatBtn("Noclip [F2]", true);
        readonly FlatBtn rapidBtn = new FlatBtn("Rapid fire [F5]", true);
        readonly FlatBtn statueBtn = new FlatBtn("Statue [Alt+6]", true);
        readonly FlatBtn moonBtn = new FlatBtn("Moon Jump [Alt+7]", true);
        readonly FlatBtn sizeBtn = new FlatBtn("Size: normal [Alt+8]", false);
        readonly FlatBtn[] speedBtns = { new FlatBtn("x1", true), new FlatBtn("x2", true), new FlatBtn("x4", true) };
        readonly Timer poll = new Timer();
        readonly ToolTip tips = new ToolTip();
        bool gameSeen;

        void Tip(Control c, string text) { tips.SetToolTip(c, text); }
        int lastToggleCount = -1;
        string lastLog = "";

        public MenuForm(string modDir)
        {
            dir = modDir;
            cmdPath = Path.Combine(dir, "c3_cmd.txt");
            statusPath = Path.Combine(dir, "c3_status.txt");
            windowBeatPath = Path.Combine(dir, "c3_window.txt");

            Text = "C3";
            FormBorderStyle = FormBorderStyle.None;
            BackColor = Theme.Bg;
            ForeColor = Theme.Text;
            StartPosition = FormStartPosition.Manual;
            Location = new Point(40, 80);
            ClientSize = new Size(FullW + 30, 645);
            TopMost = true;
            ShowInTaskbar = true;
            DoubleBuffered = true;
            Padding = new Padding(1);

            FlowLayoutPanel root = new FlowLayoutPanel();
            root.Dock = DockStyle.Fill;
            root.FlowDirection = FlowDirection.TopDown;
            root.WrapContents = false;
            root.BackColor = Theme.Bg;
            root.Padding = new Padding(14, 6, 14, 10);
            Controls.Add(root);

            // Title bar row: drag anywhere on the banner, X to close.
            Panel top = new Panel();
            top.Size = new Size(FullW, 132);
            top.Margin = new Padding(0);
            Banner banner = new Banner();
            banner.Dock = DockStyle.Fill;
            banner.MouseDown += DragWindow;
            Label close = new Label();
            close.Text = "\u2715";
            close.ForeColor = Theme.Dim;
            close.Font = Theme.Ui(11f, FontStyle.Regular);
            close.AutoSize = true;
            close.Cursor = Cursors.Hand;
            close.Location = new Point(FullW - 20, 2);
            close.Click += delegate { Close(); };
            close.MouseEnter += delegate { close.ForeColor = Theme.Red; };
            close.MouseLeave += delegate { close.ForeColor = Theme.Dim; };
            top.Controls.Add(close);
            top.Controls.Add(banner);
            close.BringToFront();
            root.Controls.Add(top);

            Label sub = MakeLabel("One Armed Robber mod menu", Theme.Dim, 9f, FontStyle.Regular);
            sub.Width = FullW; sub.TextAlign = ContentAlignment.MiddleCenter;
            root.Controls.Add(sub);

            connLabel.AutoSize = false; connLabel.Width = FullW; connLabel.Height = 22;
            connLabel.TextAlign = ContentAlignment.MiddleCenter;
            connLabel.Font = Theme.Ui(9f, FontStyle.Bold);
            root.Controls.Add(connLabel);

            // Two columns: the basics on the left, the fun stuff on the right.
            FlowLayoutPanel left = Column();
            FlowLayoutPanel right = Column();
            TableLayoutPanel cols = new TableLayoutPanel();
            cols.ColumnCount = 2; cols.RowCount = 1;
            cols.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, ColW + 16));
            cols.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, ColW));
            cols.Size = new Size(FullW, 345);
            cols.Margin = new Padding(0);
            cols.Controls.Add(left, 0, 0);
            cols.Controls.Add(right, 1, 0);
            root.Controls.Add(cols);

            // ---- left column
            left.Controls.Add(Section("MOVEMENT"));
            left.Controls.Add(Row(new Control[] { noclipBtn }));
            noclipBtn.Click += delegate { Send("noclip " + (noclipBtn.On ? "0" : "1")); };
            left.Controls.Add(MakeLabel("Space up, Left Ctrl down.  Speed: F4", Theme.Dim, 8.5f, FontStyle.Regular));
            left.Controls.Add(Row(speedBtns));
            for (int i = 0; i < speedBtns.Length; i++)
            {
                int idx = i;
                speedBtns[i].Click += delegate { Send("speed " + (idx + 1)); };
            }

            left.Controls.Add(Section("COMBAT"));
            left.Controls.Add(Row(new Control[] { rapidBtn }));
            rapidBtn.Click += delegate { Send("rapid " + (rapidBtn.On ? "0" : "1")); };

            left.Controls.Add(Section("SPAWN VALUABLES"));
            FlatBtn gold = new FlatBtn("Gold [F6]", false);
            FlatBtn cash = new FlatBtn("Cash [F7]", false);
            FlatBtn jewel = new FlatBtn("Jewels [F8]", false);
            gold.Click += delegate { Send("spawn Gold"); };
            cash.Click += delegate { Send("spawn Cash"); };
            jewel.Click += delegate { Send("spawn Jewellery"); };
            left.Controls.Add(Row(new Control[] { gold, cash, jewel }));
            hostLabel.AutoSize = false; hostLabel.Width = ColW; hostLabel.Height = 18;
            hostLabel.Font = Theme.Ui(8.5f, FontStyle.Regular);
            hostLabel.ForeColor = Theme.Dim;
            left.Controls.Add(hostLabel);


            // ---- right column
            right.Controls.Add(Section("CHAOS"));
            FlatBtn midas = new FlatBtn("Midas Touch [F3]", false);
            FlatBtn rain = new FlatBtn("Make It Rain [F10]", false);
            midas.Click += delegate { Send("midas"); };
            rain.Click += delegate { Send("rain"); };
            right.Controls.Add(Row(new Control[] { midas, rain }));
            FlatBtn yeet = new FlatBtn("Yeet Cops [F11]", false);
            yeet.Click += delegate { Send("yeet"); };
            statueBtn.Click += delegate { Send("statue " + (statueBtn.On ? "0" : "1")); };
            right.Controls.Add(Row(new Control[] { yeet, statueBtn }));
            moonBtn.Click += delegate { Send("moon " + (moonBtn.On ? "0" : "1")); };
            sizeBtn.Click += delegate { Send("size"); };
            right.Controls.Add(Row(new Control[] { moonBtn, sizeBtn }));

            right.Controls.Add(Section("SPAWN GEAR"));
            FlatBtn stand = new FlatBtn("Jewel Stand [Alt+1]", false);
            FlatBtn ram = new FlatBtn("Ram [Alt+2]", false);
            stand.Click += delegate { Send("extra JewelleryStand"); };
            ram.Click += delegate { Send("extra BatteringRam"); };
            right.Controls.Add(Row(new Control[] { stand, ram }));
            FlatBtn card = new FlatBtn("Keycard [Alt+3]", false);
            FlatBtn duffel = new FlatBtn("Duffel [Alt+4]", false);
            card.Click += delegate { Send("extra Keycard"); };
            duffel.Click += delegate { Send("extra DuffelBag"); };
            right.Controls.Add(Row(new Control[] { card, duffel }));
            FlatBtn wbag = new FlatBtn("Weapon Bag [Alt+5]", false);
            wbag.Click += delegate { Send("extra WeaponBag"); };
            right.Controls.Add(Row(new Control[] { wbag }));

            logBox.Multiline = true;
            logBox.ReadOnly = true;
            logBox.BorderStyle = BorderStyle.None;
            logBox.BackColor = Theme.Panel;
            logBox.ForeColor = Theme.Dim;
            logBox.Font = new Font("Consolas", 8.5f);
            logBox.Size = new Size(FullW, 60);
            logBox.Margin = new Padding(0, 8, 0, 4);
            root.Controls.Add(logBox);

            Label keys = MakeLabel("Insert or F1 shows / hides this window", Theme.Dim, 8.5f, FontStyle.Regular);
            keys.Width = FullW; keys.TextAlign = ContentAlignment.MiddleCenter;
            root.Controls.Add(keys);

            FlowLayoutPanel footer = new FlowLayoutPanel();
            footer.FlowDirection = FlowDirection.LeftToRight;
            footer.WrapContents = false;
            footer.AutoSize = true;
            footer.Margin = new Padding(0, 2, 0, 0);
            footer.BackColor = Theme.Bg;
            Label made = new Label();
            made.Text = "made by C3";
            made.ForeColor = Theme.Red;
            made.Font = Theme.Ui(9f, FontStyle.Bold);
            made.AutoSize = true;
            made.Margin = new Padding(0, 0, 12, 0);
            footer.Controls.Add(made);
            footer.Controls.Add(Link("GitHub", "https://github.com/c3ondeck?tab=repositories"));
            footer.Controls.Add(Link("Ko-fi", "https://ko-fi.com/c3ondeck"));
            Panel footerWrap = new Panel();
            footerWrap.Size = new Size(FullW, 22);
            footerWrap.Margin = new Padding(0);
            footerWrap.Controls.Add(footer);
            footerWrap.Layout += delegate { footer.Left = (footerWrap.Width - footer.Width) / 2; };
            root.Controls.Add(footerWrap);

            // Hover descriptions.
            tips.InitialDelay = 300; tips.ReshowDelay = 100; tips.AutoPopDelay = 15000;
            tips.OwnerDraw = true;
            tips.Draw += DrawTip;
            tips.Popup += SizeTip;
            Tip(noclipBtn, "Fly through walls, floors and doors. Space goes up, Left Ctrl goes down.");
            for (int i = 0; i < speedBtns.Length; i++)
                Tip(speedBtns[i], "Movement speed multiplier. F4 cycles x1, x2 and x4.");
            Tip(rapidBtn, "Makes your gun fire as fast as it can, and full auto. Hold a gun, then switch it on.");
            Tip(gold, "Spawns a real gold bar in front of you that you can pick up and bag.");
            Tip(cash, "Spawns a real stack of cash in front of you that you can pick up and bag.");
            Tip(jewel, "Spawns a random piece of jewellery: ring, watch, bracelet or necklace.");
            Tip(midas, "Aim at a prop or an NPC and press it to turn it into a gold bar. Players and big level pieces are safe.");
            Tip(rain, "Cash, with the odd gold bar, rains from the sky all around you.");
            Tip(yeet, "Launches every cop, guard and civilian high into the air.");
            Tip(statueBtn, "Freezes every NPC in place, mid-pose, until you turn it off.");
            Tip(moonBtn, "Low gravity: floaty movement and much higher jumps.");
            Tip(sizeBtn, "Changes your robber's size: normal, giant or tiny.");
            Tip(stand, "Spawns a jewellery display stand you can smash for loot.");
            Tip(ram, "Spawns a battering ram to break through doors.");
            Tip(card, "Spawns a keycard to open locked doors without hacking.");
            Tip(duffel, "Spawns an empty duffel bag to carry more loot.");
            Tip(wbag, "Spawns a weapon bag so you can restock mid-heist.");

            poll.Interval = 250;
            poll.Tick += delegate { try { Poll(); } catch (Exception ex) { try { File.AppendAllText(Path.Combine(dir, "c3_error.txt"), ex + "\r\n"); } catch { } } };
            poll.Start();
            Poll();
        }

        protected override void OnShown(EventArgs e)
        {
            base.OnShown(e);
            TopMost = true;
            Activate();
        }

        Label Link(string text, string url)
        {
            Label l = new Label();
            l.Text = text;
            l.ForeColor = Theme.Pink;
            l.Font = Theme.Ui(9f, FontStyle.Underline);
            l.AutoSize = true;
            l.Cursor = Cursors.Hand;
            l.Margin = new Padding(0, 0, 12, 0);
            l.Click += delegate { try { Process.Start(url); } catch { } };
            l.MouseEnter += delegate { l.ForeColor = Theme.Red; };
            l.MouseLeave += delegate { l.ForeColor = Theme.Pink; };
            Tip(l, url);
            return l;
        }

        static readonly Font TipFont = Theme.Ui(9f, FontStyle.Regular);

        void SizeTip(object sender, PopupEventArgs e)
        {
            string text = tips.GetToolTip(e.AssociatedControl);
            Size sz = TextRenderer.MeasureText(text, TipFont, new Size(260, 0), TextFormatFlags.WordBreak);
            e.ToolTipSize = new Size(sz.Width + 16, sz.Height + 12);
        }

        void DrawTip(object sender, DrawToolTipEventArgs e)
        {
            using (SolidBrush bg = new SolidBrush(Theme.Panel)) e.Graphics.FillRectangle(bg, e.Bounds);
            using (Pen p = new Pen(Theme.Red)) e.Graphics.DrawRectangle(p, 0, 0, e.Bounds.Width - 1, e.Bounds.Height - 1);
            Rectangle r = new Rectangle(8, 6, e.Bounds.Width - 16, e.Bounds.Height - 12);
            TextRenderer.DrawText(e.Graphics, e.ToolTipText, TipFont, r, Theme.Text, TextFormatFlags.WordBreak);
        }

        // Close the menu once the game has been running and then exits.
        int watchTick;
        void WatchGame()
        {
            if (watchTick++ % 8 != 0) return; // every 2 seconds
            bool running = false;
            try { running = Process.GetProcessesByName("OAR-Win64-Shipping").Length > 0; } catch { }
            if (running) gameSeen = true;
            else if (gameSeen) Close();
        }

        const int ColW = 270;
        const int FullW = ColW * 2 + 16;

        static FlowLayoutPanel Column()
        {
            FlowLayoutPanel c = new FlowLayoutPanel();
            c.FlowDirection = FlowDirection.TopDown;
            c.WrapContents = false;
            c.Dock = DockStyle.Fill;
            c.Margin = new Padding(0);
            c.Padding = new Padding(0);
            c.BackColor = Theme.Bg;
            return c;
        }

        static Label MakeLabel(string text, Color color, float size, FontStyle style)
        {
            Label l = new Label();
            l.Text = text; l.ForeColor = color; l.Font = Theme.Ui(size, style);
            l.AutoSize = false; l.Width = ColW; l.Height = (int)(size * 2.2f);
            l.Margin = new Padding(0);
            return l;
        }

        static Control Section(string text)
        {
            Label l = MakeLabel(text, Theme.Red, 8.5f, FontStyle.Bold);
            l.Margin = new Padding(0, 10, 0, 2);
            return l;
        }

        static Control Row(Control[] items)
        {
            TableLayoutPanel t = new TableLayoutPanel();
            t.ColumnCount = items.Length;
            t.RowCount = 1;
            t.Width = ColW; t.Height = 46;
            t.Margin = new Padding(0);
            for (int i = 0; i < items.Length; i++)
            {
                t.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100f / items.Length));
                items[i].Dock = DockStyle.Fill;
                t.Controls.Add(items[i], i, 0);
            }
            return t;
        }

        void DragWindow(object s, MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left) return;
            try { ReleaseCapture(); SendMessage(Handle, 0xA1, 0x2, 0); } // WM_NCLBUTTONDOWN, HTCAPTION
            catch { }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            using (Pen p = new Pen(Theme.DarkRed))
                e.Graphics.DrawRectangle(p, 0, 0, Width - 1, Height - 1);
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            try { RegisterHotKey(Handle, HOTKEY_ID, 0x4000 /* MOD_NOREPEAT */, VK_INSERT); } catch { }
        }

        protected override void OnFormClosed(FormClosedEventArgs e)
        {
            try { UnregisterHotKey(Handle, HOTKEY_ID); } catch { }
            try { File.Delete(windowBeatPath); } catch { }
            base.OnFormClosed(e);
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == WM_HOTKEY && m.WParam.ToInt32() == HOTKEY_ID) ToggleVisible();
            base.WndProc(ref m);
        }

        void ToggleVisible()
        {
            if (Visible && WindowState != FormWindowState.Minimized) { Hide(); }
            else { Show(); WindowState = FormWindowState.Normal; TopMost = true; Activate(); }
        }

        void Send(string cmd)
        {
            for (int attempt = 0; attempt < 5; attempt++)
            {
                try { File.AppendAllText(cmdPath, cmd + "\n"); return; }
                catch (IOException) { System.Threading.Thread.Sleep(20); }
            }
        }

        Dictionary<string, string> ReadStatus(out DateTime written)
        {
            written = DateTime.MinValue;
            Dictionary<string, string> d = new Dictionary<string, string>();
            try
            {
                if (!File.Exists(statusPath)) return d;
                written = File.GetLastWriteTimeUtc(statusPath);
                string[] lines;
                using (FileStream fs = new FileStream(statusPath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                using (StreamReader r = new StreamReader(fs))
                    lines = r.ReadToEnd().Split(new char[] { '\n' });
                List<string> log = new List<string>();
                foreach (string raw in lines)
                {
                    string line = raw.TrimEnd('\r');
                    if (line.StartsWith("log=")) { log.Add(line.Substring(4)); continue; }
                    int eq = line.IndexOf('=');
                    if (eq > 0) d[line.Substring(0, eq)] = line.Substring(eq + 1);
                }
                d["__log"] = string.Join("\r\n", log.ToArray());
            }
            catch { }
            return d;
        }

        void Poll()
        {
            WatchGame();
            try { File.WriteAllText(windowBeatPath, DateTime.UtcNow.Ticks.ToString()); } catch { }

            DateTime written;
            Dictionary<string, string> s = ReadStatus(out written);
            bool live = written != DateTime.MinValue && (DateTime.UtcNow - written).TotalSeconds < 3;
            connLabel.Text = live ? "\u25CF  Connected to game" : "\u25CB  Waiting for One Armed Robber...";
            connLabel.ForeColor = live ? Theme.Green : Theme.Dim;
            if (!live) return;

            noclipBtn.On = Get(s, "noclip") == "1";
            rapidBtn.On = Get(s, "rapid") == "1";
            statueBtn.On = Get(s, "statue") == "1";
            moonBtn.On = Get(s, "moon") == "1";
            string sz = Get(s, "size");
            sizeBtn.Text = "Size: " + (sz == "2" ? "GIANT" : sz == "3" ? "tiny" : "normal") + " [Alt+8]";
            sizeBtn.On = sz == "2" || sz == "3";
            string sp = Get(s, "speed");
            for (int i = 0; i < speedBtns.Length; i++) speedBtns[i].On = sp == (i + 1).ToString();
            string host = Get(s, "host");
            hostLabel.Text = host == "1" ? "You're the host: spawns are on." : host == "0" ? "Client: spawns need solo or host." : "Load into a level to spawn.";

            string log = Get(s, "__log");
            if (log != lastLog) { lastLog = log; logBox.Text = log; logBox.SelectionStart = logBox.Text.Length; logBox.ScrollToCaret(); }

            int tc;
            if (int.TryParse(Get(s, "toggle"), out tc))
            {
                if (lastToggleCount >= 0 && tc != lastToggleCount) ToggleVisible();
                lastToggleCount = tc;
            }
        }

        static string Get(Dictionary<string, string> d, string k)
        {
            string v;
            return d.TryGetValue(k, out v) ? v : "";
        }
    }

    static class Program
    {
        static string dir;

        static void LogError(object e)
        {
            try { File.AppendAllText(Path.Combine(dir, "c3_error.txt"), DateTime.Now.ToString("s") + "  " + e + "\r\n\r\n"); } catch { }
        }

        [STAThread]
        static void Main(string[] args)
        {
            dir = AppDomain.CurrentDomain.BaseDirectory;
            AppDomain.CurrentDomain.UnhandledException += delegate(object s, UnhandledExceptionEventArgs e) { LogError(e.ExceptionObject); };
            Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
            Application.ThreadException += delegate(object s, System.Threading.ThreadExceptionEventArgs e) { LogError(e.Exception); };

            // Close any older copy (a stuck one would otherwise block this one).
            int me = Process.GetCurrentProcess().Id;
            foreach (string name in new string[] { "C3", "C3Menu" })
            {
                foreach (Process p in Process.GetProcessesByName(name))
                {
                    if (p.Id == me) continue;
                    try { p.Kill(); p.WaitForExit(2000); } catch { }
                }
            }

            try
            {
                // --launch: start the game through Steam as well.
                foreach (string a in args)
                {
                    if (a == "--launch")
                    {
                        string idFile = Path.Combine(dir, "appid.txt");
                        string id = File.Exists(idFile) ? File.ReadAllText(idFile).Trim() : "";
                        try { if (id.Length > 0) Process.Start("steam://rungameid/" + id); } catch { }
                    }
                }

                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new MenuForm(dir));
            }
            catch (Exception e)
            {
                LogError(e);
                MessageBox.Show("C3 menu crashed:\n\n" + e.Message + "\n\nDetails are in c3_error.txt.", "C3", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }
    }
}
