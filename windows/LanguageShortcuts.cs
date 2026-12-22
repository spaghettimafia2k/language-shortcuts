// Language Shortcuts for Windows.
// Select text, press the shortcut, and the text is re-typed as if the other keyboard had been active.
// Written for the C# 5 compiler that ships with Windows, so no SDK is needed to build it.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Language Shortcuts")]
[assembly: AssemblyProduct("Language Shortcuts")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

static class Native
{
    [DllImport("user32.dll", SetLastError = true)] public static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vk);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, IntPtr pid);
    [DllImport("user32.dll")] public static extern IntPtr GetKeyboardLayout(uint thread);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr LoadKeyboardLayout(string id, uint flags);
    [DllImport("user32.dll")] public static extern bool UnloadKeyboardLayout(IntPtr hkl);
    [DllImport("user32.dll")] public static extern int GetKeyboardLayoutList(int n, IntPtr[] list);
    [DllImport("user32.dll")] public static extern uint MapVirtualKeyEx(uint code, uint type, IntPtr hkl);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int ToUnicodeEx(uint vk, uint sc, byte[] state, StringBuilder buf, int len, uint flags, IntPtr hkl);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);

    [DllImport("user32.dll")] public static extern uint GetClipboardSequenceNumber();
    [DllImport("user32.dll")] public static extern bool OpenClipboard(IntPtr h);
    [DllImport("user32.dll")] public static extern bool CloseClipboard();
    [DllImport("user32.dll")] public static extern bool EmptyClipboard();
    [DllImport("user32.dll")] public static extern uint EnumClipboardFormats(uint f);
    [DllImport("user32.dll")] public static extern IntPtr GetClipboardData(uint f);
    [DllImport("user32.dll")] public static extern IntPtr SetClipboardData(uint f, IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern uint RegisterClipboardFormat(string name);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClipboardFormatName(uint f, StringBuilder s, int n);
    [DllImport("kernel32.dll")] public static extern IntPtr GlobalAlloc(uint flags, UIntPtr size);
    [DllImport("kernel32.dll")] public static extern IntPtr GlobalFree(IntPtr h);
    [DllImport("kernel32.dll")] public static extern IntPtr GlobalLock(IntPtr h);
    [DllImport("kernel32.dll")] public static extern bool GlobalUnlock(IntPtr h);
    [DllImport("kernel32.dll")] public static extern UIntPtr GlobalSize(IntPtr h);

    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)]
    public struct GUITHREADINFO
    {
        public int cbSize, flags;
        public IntPtr hwndActive, hwndFocus, hwndCapture, hwndMenuOwner, hwndMoveSize, hwndCaret;
        public RECT rcCaret;
    }
    [DllImport("user32.dll")] public static extern bool GetGUIThreadInfo(uint thread, ref GUITHREADINFO info);

    [StructLayout(LayoutKind.Sequential)]
    public struct MOUSEINPUT { public int dx, dy; public uint data, flags, time; public IntPtr extra; }
    [StructLayout(LayoutKind.Sequential)]
    public struct KEYBDINPUT { public ushort vk, sc; public uint flags, time; public IntPtr extra; }
    // MOUSEINPUT is the largest member and gives the union its correct size on 32 and 64 bit.
    [StructLayout(LayoutKind.Explicit)]
    public struct UNION { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; }
    [StructLayout(LayoutKind.Sequential)]
    public struct INPUT { public uint type; public UNION u; }
    [DllImport("user32.dll", SetLastError = true)] public static extern uint SendInput(uint n, INPUT[] inputs, int size);

    public static void Key(int vk, bool up)
    {
        INPUT i = new INPUT();
        i.type = 1;
        i.u.ki.vk = (ushort)vk;
        i.u.ki.sc = (ushort)MapVirtualKeyEx((uint)vk, 0, IntPtr.Zero);
        bool extended = vk == 0x5B || vk == 0x5C || vk == 0xA3 || vk == 0xA5;
        i.u.ki.flags = (up ? 2u : 0u) | (extended ? 1u : 0u);
        SendInput(1, new[] { i }, Marshal.SizeOf(typeof(INPUT)));
    }

    public static void CtrlPlus(char letter)
    {
        Key(0xA2, false); Key(letter, false); Key(letter, true); Key(0xA2, true);
    }
}

// Converts text between two keyboard layouts, using the key tables of Windows itself.
class LayoutPair
{
    readonly Dictionary<string, string> aToB = new Dictionary<string, string>();
    readonly Dictionary<string, string> bToA = new Dictionary<string, string>();
    readonly HashSet<string> inA = new HashSet<string>();
    readonly HashSet<string> inB = new HashSet<string>();

    public LayoutPair(IntPtr a, IntPtr b)
    {
        // Order matters: when one character is on two keys, the plain key wins.
        for (int state = 0; state < 4; state++)
            foreach (uint sc in ScanCodes())
            {
                string ca = Char(a, sc, state), cb = Char(b, sc, state);
                if (ca != null) inA.Add(ca);
                if (cb != null) inB.Add(cb);
                if (ca == null || cb == null) continue;
                if (!aToB.ContainsKey(ca)) aToB[ca] = cb;
                if (!bToA.ContainsKey(cb)) bToA[cb] = ca;
            }
    }

    static IEnumerable<uint> ScanCodes()
    {
        for (uint i = 0x02; i <= 0x0D; i++) yield return i; // digit row
        for (uint i = 0x10; i <= 0x1B; i++) yield return i; // Q row
        for (uint i = 0x1E; i <= 0x29; i++) yield return i; // A row and grave
        for (uint i = 0x2B; i <= 0x35; i++) yield return i; // backslash and Z row
        yield return 0x56;                                  // extra ISO key
    }

    // state bit 0 = Shift, bit 1 = AltGr
    static string Char(IntPtr hkl, uint sc, int state)
    {
        uint vk = Native.MapVirtualKeyEx(sc, 3, hkl);
        if (vk == 0) return null;
        byte[] keys = new byte[256];
        if ((state & 1) != 0) keys[0x10] = 0x80;
        if ((state & 2) != 0) { keys[0x11] = 0x80; keys[0x12] = 0x80; }
        StringBuilder sb = new StringBuilder(8);
        // Flag 4: do not change the dead-key state of the system.
        int n = Native.ToUnicodeEx(vk, sc, keys, sb, sb.Capacity, 4, hkl);
        if (n == 0 || sb.Length == 0) return null;
        string s = n < 0 ? sb.ToString(0, 1) : sb.ToString(0, Math.Min(n, sb.Length));
        return s[0] <= ' ' ? null : s;
    }

    // Uses the characters that only one of the two layouts can type. Null means the text does not tell.
    public bool? IsFromA(string text)
    {
        int a = 0, b = 0;
        foreach (char c in text)
        {
            string s = c.ToString();
            bool isA = inA.Contains(s), isB = inB.Contains(s);
            if (isA && !isB) a++;
            if (isB && !isA) b++;
        }
        if (a == b) return null;
        return a > b;
    }

    public string Convert(string text, bool fromA)
    {
        Dictionary<string, string> map = fromA ? aToB : bToA;
        StringBuilder result = new StringBuilder();
        for (int i = 0; i < text.Length; )
        {
            // Some keys type more than one character (Arabic lam-alef), so try the longest match first.
            int len = Math.Min(3, text.Length - i);
            string hit = null;
            for (; len > 0; len--)
                if (map.TryGetValue(text.Substring(i, len), out hit)) break;
            if (hit != null) { result.Append(hit); i += len; }
            else result.Append(text[i++]);
        }
        return result.ToString();
    }
}

// Raw clipboard access, so images, files and rich text survive a conversion.
static class Clip
{
    const uint CF_UNICODETEXT = 13;

    static bool Open(IntPtr owner)
    {
        for (int i = 0; i < 40; i++)
        {
            if (Native.OpenClipboard(owner)) return true;
            Thread.Sleep(10);
        }
        return false;
    }

    static byte[] Read(uint format)
    {
        IntPtr h = Native.GetClipboardData(format);
        if (h == IntPtr.Zero) return null;
        IntPtr p = Native.GlobalLock(h);
        if (p == IntPtr.Zero) return null;
        try
        {
            byte[] data = new byte[(int)Native.GlobalSize(h).ToUInt32()];
            Marshal.Copy(p, data, 0, data.Length);
            return data;
        }
        finally { Native.GlobalUnlock(h); }
    }

    static void Write(uint format, byte[] data)
    {
        IntPtr h = Native.GlobalAlloc(2, new UIntPtr((uint)Math.Max(1, data.Length)));
        if (h == IntPtr.Zero) return;
        Marshal.Copy(data, 0, Native.GlobalLock(h), data.Length);
        Native.GlobalUnlock(h);
        if (Native.SetClipboardData(format, h) == IntPtr.Zero) Native.GlobalFree(h);
    }

    // True for formats that are plain memory. GDI handles and OLE pointers cannot be copied.
    // Windows makes the skipped bitmap formats again from CF_DIB.
    static bool CanCopy(uint f)
    {
        if (f == 2 || f == 3 || f == 9 || f == 14) return false;
        if (f >= 0x80 && f <= 0x8E) return false;
        if (f >= 0x200 && f <= 0x3FF) return false;
        if (f < 0xC000) return true;
        StringBuilder name = new StringBuilder(256);
        Native.GetClipboardFormatName(f, name, name.Capacity);
        string s = name.ToString();
        return s != "DataObject" && s != "Ole Private Data";
    }

    // Null means the clipboard could not be opened. In that case nothing must be overwritten.
    public static List<KeyValuePair<uint, byte[]>> Save(IntPtr owner)
    {
        if (!Open(owner)) return null;
        List<KeyValuePair<uint, byte[]>> items = new List<KeyValuePair<uint, byte[]>>();
        try
        {
            for (uint f = Native.EnumClipboardFormats(0); f != 0; f = Native.EnumClipboardFormats(f))
            {
                if (!CanCopy(f)) continue;
                byte[] data = Read(f);
                if (data != null) items.Add(new KeyValuePair<uint, byte[]>(f, data));
            }
        }
        finally { Native.CloseClipboard(); }
        return items;
    }

    public static bool Set(IntPtr owner, List<KeyValuePair<uint, byte[]>> items)
    {
        if (!Open(owner)) return false;
        try
        {
            Native.EmptyClipboard();
            foreach (KeyValuePair<uint, byte[]> item in items) Write(item.Key, item.Value);
        }
        finally { Native.CloseClipboard(); }
        return true;
    }

    public static string GetText(IntPtr owner)
    {
        if (!Open(owner)) return null;
        try
        {
            byte[] data = Read(CF_UNICODETEXT);
            if (data == null) return null;
            string s = Encoding.Unicode.GetString(data);
            int end = s.IndexOf('\0');
            return end < 0 ? s : s.Substring(0, end);
        }
        finally { Native.CloseClipboard(); }
    }

    public static bool SetText(IntPtr owner, string text)
    {
        List<KeyValuePair<uint, byte[]>> items = new List<KeyValuePair<uint, byte[]>>();
        items.Add(new KeyValuePair<uint, byte[]>(CF_UNICODETEXT, Encoding.Unicode.GetBytes(text + "\0")));
        // Keeps the temporary text out of the Win+V history.
        items.Add(new KeyValuePair<uint, byte[]>(
            Native.RegisterClipboardFormat("ExcludeClipboardContentFromMonitorProcessing"), new byte[4]));
        return Set(owner, items);
    }
}

class Keyboard
{
    public IntPtr Handle;
    public string Name;
    public override string ToString() { return Name; }

    public static List<Keyboard> Installed()
    {
        List<Keyboard> list = new List<Keyboard>();
        foreach (InputLanguage lang in InputLanguage.InstalledInputLanguages)
        {
            Keyboard k = new Keyboard();
            k.Handle = lang.Handle;
            k.Name = lang.Culture.EnglishName + " - " + lang.LayoutName;
            list.Add(k);
        }
        return list;
    }
}

class Settings
{
    const string Key = @"Software\LanguageShortcuts";
    public const uint Alt = 1, Ctrl = 2, Shift = 4, Win = 8;

    // Win + Shift + ` (the grave key is the key that Windows offers for language switching).
    public uint Mods = Win | Shift;
    public uint Vk = 0xC0;
    public string First = "", Second = "";
    public bool SwitchKeyboard = true;

    public static Settings Load()
    {
        Settings s = new Settings();
        using (RegistryKey k = Registry.CurrentUser.OpenSubKey(Key))
        {
            if (k == null) return s;
            uint mods = System.Convert.ToUInt32(k.GetValue("Mods", (int)s.Mods));
            uint vk = System.Convert.ToUInt32(k.GetValue("Vk", (int)s.Vk));
            if (Problem(mods, vk) == null) { s.Mods = mods; s.Vk = vk; }
            s.First = k.GetValue("First", "").ToString();
            s.Second = k.GetValue("Second", "").ToString();
            s.SwitchKeyboard = System.Convert.ToInt32(k.GetValue("SwitchKeyboard", 1)) != 0;
        }
        return s;
    }

    public void Save()
    {
        using (RegistryKey k = Registry.CurrentUser.CreateSubKey(Key))
        {
            k.SetValue("Mods", (int)Mods);
            k.SetValue("Vk", (int)Vk);
            k.SetValue("First", First);
            k.SetValue("Second", Second);
            k.SetValue("SwitchKeyboard", SwitchKeyboard ? 1 : 0);
        }
    }

    public static void Delete() { Registry.CurrentUser.DeleteSubKeyTree(Key, false); }

    // Returns the reason why a shortcut is not allowed, or null.
    public static string Problem(uint mods, uint vk)
    {
        if (vk == 0) return "Press one more key together with Ctrl, Alt, Shift or Win.";
        if ((mods & (Alt | Ctrl | Win)) == 0) return "Use 2 or more keys. Include Ctrl, Alt or Win.";
        if (mods == Ctrl && (vk == 'C' || vk == 'V')) return "Ctrl+C and Ctrl+V are reserved for copy and paste.";
        return null;
    }

    public static string Describe(uint mods, uint vk)
    {
        string s = "";
        if ((mods & Win) != 0) s += "Win + ";
        if ((mods & Ctrl) != 0) s += "Ctrl + ";
        if ((mods & Alt) != 0) s += "Alt + ";
        if ((mods & Shift) != 0) s += "Shift + ";
        if (vk == 0) return s + "...";
        uint c = Native.MapVirtualKeyEx(vk, 2, IntPtr.Zero) & 0xFFFF;
        if (vk == 0xC0) return s + "`";
        if (c > ' ' && c < 127 && !(vk >= 0x60 && vk <= 0x6F)) return s + (char)c;
        return s + (Keys)vk;
    }

    // Finds the two chosen keyboards. Falls back to the first two different ones.
    public bool Pick(out Keyboard a, out Keyboard b)
    {
        List<Keyboard> all = Keyboard.Installed();
        a = all.Find(k => k.Name == First);
        b = all.Find(k => k.Name == Second);
        if (a == null)
        {
            Keyboard other = b;
            a = all.Find(k => other == null || k.Handle != other.Handle);
        }
        if (b == null)
        {
            Keyboard other = a;
            b = all.Find(k => other != null && k.Handle != other.Handle && LangOf(k) != LangOf(other))
                ?? all.Find(k => other != null && k.Handle != other.Handle);
        }
        return a != null && b != null && a.Handle != b.Handle;
    }

    static long LangOf(Keyboard k) { return k.Handle.ToInt64() & 0xFFFF; }
}

// Hidden window that owns the shortcut, the tray icon and the conversion.
class Host : NativeWindow
{
    public const string Title = "LanguageShortcutsHostWindow";
    public const int WM_QUIT_APP = 0x8001, WM_SHOW_SETTINGS = 0x8002;
    const int WM_HOTKEY = 0x0312, WM_INPUTLANGCHANGEREQUEST = 0x0050;

    public Settings Settings = Settings.Load();
    readonly NotifyIcon tray = new NotifyIcon();
    SettingsForm form;
    int busy;

    public Host(bool showSettings)
    {
        CreateParams cp = new CreateParams();
        cp.Caption = Title;
        CreateHandle(cp);

        ContextMenuStrip menu = new ContextMenuStrip();
        menu.Items.Add("Settings", null, delegate { ShowSettings(); });
        menu.Items.Add("Uninstall", null, delegate { Installer.AskUninstall(); });
        menu.Items.Add("Exit", null, delegate { Quit(); });
        tray.Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        tray.ContextMenuStrip = menu;
        tray.DoubleClick += delegate { ShowSettings(); };
        tray.Visible = true;

        bool ok = Register();
        if (!ok) Tell("Another program uses " + Current() + ". Choose a different shortcut.");
        if (showSettings || !ok) ShowSettings();
    }

    string Current() { return Settings.Describe(Settings.Mods, Settings.Vk); }

    void UpdateTip() { tray.Text = "Language Shortcuts (" + Current() + ")"; }

    void Tell(string text)
    {
        tray.ShowBalloonTip(4000, "Language Shortcuts", text, ToolTipIcon.Info);
    }

    public bool Register()
    {
        Unregister();
        UpdateTip();
        return Native.RegisterHotKey(Handle, 1, Settings.Mods | 0x4000, Settings.Vk); // 0x4000: no repeat
    }

    public void Unregister() { Native.UnregisterHotKey(Handle, 1); }

    void ShowSettings()
    {
        if (form == null || form.IsDisposed) form = new SettingsForm(this);
        form.Show();
        form.WindowState = FormWindowState.Normal;
        Native.SetForegroundWindow(form.Handle);
    }

    void Quit()
    {
        Unregister();
        tray.Visible = false;
        tray.Dispose();
        Application.Exit();
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == WM_HOTKEY) Start();
        else if (m.Msg == WM_QUIT_APP) Quit();
        else if (m.Msg == WM_SHOW_SETTINGS) ShowSettings();
        base.WndProc(ref m);
    }

    void Start()
    {
        if (Interlocked.Exchange(ref busy, 1) == 1) return;
        Keyboard a, b;
        if (!Settings.Pick(out a, out b))
        {
            busy = 0;
            Tell("Add a second keyboard language in Windows Settings first.");
            return;
        }
        bool switchKeyboard = Settings.SwitchKeyboard;
        IntPtr owner = Handle;
        // A worker thread, because this window must answer clipboard messages while the other app copies.
        ThreadPool.QueueUserWorkItem(delegate
        {
            try { Run(owner, a.Handle, b.Handle, switchKeyboard); }
            catch (Exception e) { Debug.WriteLine(e); }
            finally { Interlocked.Exchange(ref busy, 0); }
        });
    }

    static void Run(IntPtr owner, IntPtr a, IntPtr b, bool switchKeyboard)
    {
        IntPtr window = Native.GetForegroundWindow();
        if (window == IntPtr.Zero || IsTerminal(window)) return;
        uint thread = Native.GetWindowThreadProcessId(window, IntPtr.Zero);

        ReleaseModifiers();

        List<KeyValuePair<uint, byte[]>> saved = Clip.Save(owner);
        if (saved == null) return;

        uint before = Native.GetClipboardSequenceNumber();
        Native.CtrlPlus('C');
        if (!WaitForCopy(before)) return; // nothing is selected

        uint ours = Native.GetClipboardSequenceNumber();
        try
        {
            string text = Clip.GetText(owner);
            if (string.IsNullOrEmpty(text)) return;

            LayoutPair pair = new LayoutPair(a, b);
            bool fromA = pair.IsFromA(text) ?? (Native.GetKeyboardLayout(thread) != b);
            string converted = pair.Convert(text, fromA);

            if (Native.GetForegroundWindow() != window) return;
            if (converted != text)
            {
                if (!Clip.SetText(owner, converted)) return;
                ours = Native.GetClipboardSequenceNumber();
                Native.CtrlPlus('V');
            }
            if (switchKeyboard)
                Native.PostMessage(FocusedWindow(window, thread), WM_INPUTLANGCHANGEREQUEST, IntPtr.Zero, fromA ? b : a);
            Thread.Sleep(500); // give slow apps time to read the clipboard
        }
        finally
        {
            // Do not overwrite something that the user copied in the meantime.
            if (Native.GetClipboardSequenceNumber() == ours) Clip.Set(owner, saved);
        }
    }

    // Ctrl+C stops programs in a terminal, and a terminal cannot replace selected text.
    static bool IsTerminal(IntPtr window)
    {
        StringBuilder sb = new StringBuilder(128);
        Native.GetClassName(window, sb, sb.Capacity);
        string c = sb.ToString();
        return c == "ConsoleWindowClass" || c == "CASCADIA_HOSTING_WINDOW_CLASS" || c == "mintty" || c == "PuTTY";
    }

    static void ReleaseModifiers()
    {
        // An unassigned key: stops Windows from opening the Start menu or a menu bar on release.
        Native.Key(0xE8, false);
        Native.Key(0xE8, true);
        int[] mods = { 0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0x5B, 0x5C };
        for (int i = 0; i < 100; i++)
        {
            if (!Array.Exists(mods, IsDown)) return;
            Thread.Sleep(10);
        }
        foreach (int vk in mods) if (IsDown(vk)) Native.Key(vk, true);
    }

    static bool IsDown(int vk) { return (Native.GetAsyncKeyState(vk) & 0x8000) != 0; }

    static bool WaitForCopy(uint before)
    {
        int i = 0;
        for (; i < 80 && Native.GetClipboardSequenceNumber() == before; i++) Thread.Sleep(10);
        if (i == 80) return false;
        // Many apps write several formats. Wait until the number stops changing.
        uint last;
        do { last = Native.GetClipboardSequenceNumber(); Thread.Sleep(30); }
        while (Native.GetClipboardSequenceNumber() != last && i++ < 100);
        return true;
    }

    static IntPtr FocusedWindow(IntPtr window, uint thread)
    {
        Native.GUITHREADINFO info = new Native.GUITHREADINFO();
        info.cbSize = Marshal.SizeOf(info);
        if (Native.GetGUIThreadInfo(thread, ref info) && info.hwndFocus != IntPtr.Zero) return info.hwndFocus;
        return window;
    }
}

// Records a key combination. The shortcut is off while the box has the focus.
class ShortcutBox : TextBox
{
    public uint Mods, Vk;
    public event EventHandler Recorded;

    public ShortcutBox() { ReadOnly = true; BackColor = SystemColors.Window; TextAlign = HorizontalAlignment.Center; ShortcutsEnabled = false; }

    public void Set(uint mods, uint vk) { Mods = mods; Vk = vk; Text = Settings.Describe(mods, vk); }

    protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
    {
        int vk = (int)(keyData & Keys.KeyCode);
        uint mods = 0;
        if ((keyData & Keys.Control) != 0) mods |= Settings.Ctrl;
        if ((keyData & Keys.Alt) != 0) mods |= Settings.Alt;
        if ((keyData & Keys.Shift) != 0) mods |= Settings.Shift;
        if (Native.GetAsyncKeyState(0x5B) < 0 || Native.GetAsyncKeyState(0x5C) < 0) mods |= Settings.Win;
        if (vk == (int)Keys.Tab && (mods & ~Settings.Shift) == 0) return base.ProcessCmdKey(ref msg, keyData);
        bool isModifier = (vk >= 0x10 && vk <= 0x12) || vk == 0x5B || vk == 0x5C;
        Set(mods, isModifier ? 0 : (uint)vk);
        if (Recorded != null) Recorded(this, EventArgs.Empty);
        return true;
    }
}

class SettingsForm : Form
{
    readonly Host host;
    readonly ShortcutBox box = new ShortcutBox();
    readonly ComboBox first = new ComboBox(), second = new ComboBox();
    readonly CheckBox switchKeyboard = new CheckBox();
    readonly Label status = new Label();

    public SettingsForm(Host host)
    {
        this.host = host;
        SuspendLayout();
        AutoScaleDimensions = new SizeF(96F, 96F);
        AutoScaleMode = AutoScaleMode.Dpi;
        Font = new Font("Segoe UI", 9.75F);
        Text = "Language Shortcuts";
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(440, 372);

        AddLabel("Shortcut: click the box, then press 2 or more keys together", 16);
        Place(box, 40, 28);
        box.Font = new Font("Segoe UI", 12F);
        AddLabel("Keyboard 1", 90);
        Place(first, 112, 28);
        AddLabel("Keyboard 2", 152);
        Place(second, 174, 28);
        Place(switchKeyboard, 214, 26);
        switchKeyboard.Text = "Also switch the active keyboard after a conversion";
        Place(status, 246, 66);

        Button save = new Button();
        save.Text = "Save";
        save.SetBounds(320, 324, 104, 32);
        save.Click += delegate { SaveSettings(); };
        Controls.Add(save);

        first.DropDownStyle = second.DropDownStyle = ComboBoxStyle.DropDownList;
        foreach (Keyboard k in Keyboard.Installed()) { first.Items.Add(k); second.Items.Add(k); }
        Keyboard a, b;
        bool ok = host.Settings.Pick(out a, out b);
        if (a != null) first.SelectedIndex = first.FindStringExact(a.Name);
        if (b != null) second.SelectedIndex = second.FindStringExact(b.Name);
        switchKeyboard.Checked = host.Settings.SwitchKeyboard;
        box.Set(host.Settings.Mods, host.Settings.Vk);
        Say(ok ? "Select text in any app, then press the shortcut."
               : "Only one keyboard is installed. Add a second language in Windows Settings, then open this window again.", !ok);

        box.Enter += delegate { host.Unregister(); };
        box.Leave += delegate { host.Register(); };
        box.Recorded += delegate
        {
            string problem = Settings.Problem(box.Mods, box.Vk);
            Say(problem ?? "Click Save to use this shortcut.", problem != null && box.Vk != 0);
        };
        Deactivate += delegate { host.Register(); };
        Activated += delegate { if (box.Focused) host.Unregister(); };
        FormClosed += delegate { host.Register(); };
        ActiveControl = save;
        ResumeLayout(false);
    }

    void AddLabel(string text, int y)
    {
        Label l = new Label();
        l.Text = text;
        Place(l, y, 22);
    }

    void Place(Control c, int y, int h) { c.SetBounds(16, y, 408, h); Controls.Add(c); }

    void Say(string text, bool error) { status.Text = text; status.ForeColor = error ? Color.Firebrick : Color.DimGray; }

    void SaveSettings()
    {
        string problem = Settings.Problem(box.Mods, box.Vk);
        Keyboard a = first.SelectedItem as Keyboard, b = second.SelectedItem as Keyboard;
        if (problem == null && (a == null || b == null || a.Handle == b.Handle)) problem = "Choose two different keyboards.";
        if (problem != null) { Say(problem, true); return; }

        uint oldMods = host.Settings.Mods, oldVk = host.Settings.Vk;
        host.Settings.Mods = box.Mods;
        host.Settings.Vk = box.Vk;
        if (!host.Register())
        {
            host.Settings.Mods = oldMods;
            host.Settings.Vk = oldVk;
            host.Register();
            Say("Windows or another program uses " + box.Text + ". Choose a different shortcut.", true);
            return;
        }
        host.Settings.First = a.Name;
        host.Settings.Second = b.Name;
        host.Settings.SwitchKeyboard = switchKeyboard.Checked;
        host.Settings.Save();
        Say("Saved. Select text in any app, then press " + box.Text + ".", false);
    }
}

// Installs for the current user only. No administrator rights are necessary.
static class Installer
{
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    const string UninstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\LanguageShortcuts";
    static readonly string Dir = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\LanguageShortcuts");
    static readonly string Exe = Path.Combine(Dir, "LanguageShortcuts.exe");
    static readonly string Link = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.Programs), "Language Shortcuts.lnk");

    public static bool IsInstalledCopy
    {
        get { return string.Equals(Application.ExecutablePath, Exe, StringComparison.OrdinalIgnoreCase); }
    }

    public static void Install()
    {
        StopRunning();
        Directory.CreateDirectory(Dir);
        File.Copy(Application.ExecutablePath, Exe, true);
        using (RegistryKey k = Registry.CurrentUser.CreateSubKey(RunKey))
            k.SetValue("LanguageShortcuts", "\"" + Exe + "\" /background");
        using (RegistryKey k = Registry.CurrentUser.CreateSubKey(UninstallKey))
        {
            k.SetValue("DisplayName", "Language Shortcuts");
            k.SetValue("DisplayVersion", Application.ProductVersion);
            k.SetValue("DisplayIcon", Exe);
            k.SetValue("InstallLocation", Dir);
            k.SetValue("UninstallString", "\"" + Exe + "\" /uninstall");
            k.SetValue("NoModify", 1);
            k.SetValue("NoRepair", 1);
        }
        CreateLink();
        Process.Start(Exe);
    }

    static void CreateLink()
    {
        Type t = Type.GetTypeFromProgID("WScript.Shell");
        object shell = Activator.CreateInstance(t);
        object link = t.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { Link });
        link.GetType().InvokeMember("TargetPath", BindingFlags.SetProperty, null, link, new object[] { Exe });
        link.GetType().InvokeMember("Save", BindingFlags.InvokeMethod, null, link, null);
    }

    public static void AskUninstall()
    {
        if (MessageBox.Show("Remove Language Shortcuts from this computer?", "Language Shortcuts",
            MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes) Uninstall();
    }

    public static void Uninstall()
    {
        using (RegistryKey k = Registry.CurrentUser.CreateSubKey(RunKey)) k.DeleteValue("LanguageShortcuts", false);
        Registry.CurrentUser.DeleteSubKeyTree(UninstallKey, false);
        Settings.Delete();
        File.Delete(Link);
        Native.PostMessage(Native.FindWindow(null, Host.Title), Host.WM_QUIT_APP, IntPtr.Zero, IntPtr.Zero);
        // A running program cannot delete itself, so cmd deletes the two fixed paths after a short wait.
        ProcessStartInfo p = new ProcessStartInfo("cmd.exe",
            "/c ping -n 4 127.0.0.1 >nul & del \"" + Exe + "\" & rmdir \"" + Dir + "\"");
        p.CreateNoWindow = true;
        p.UseShellExecute = false;
        p.WorkingDirectory = Path.GetTempPath();
        Process.Start(p);
    }

    static void StopRunning()
    {
        for (int i = 0; i < 50; i++)
        {
            IntPtr h = Native.FindWindow(null, Host.Title);
            if (h == IntPtr.Zero) break;
            Native.PostMessage(h, Host.WM_QUIT_APP, IntPtr.Zero, IntPtr.Zero);
            Thread.Sleep(100);
        }
        Thread.Sleep(300); // the process needs a moment to unlock its file
    }
}

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        string arg = args.Length > 0 ? args[0].ToLowerInvariant() : "";
        if (arg == "/selftest") return SelfTest();

        Native.SetProcessDPIAware();
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);

        if (arg == "/uninstall") { Installer.AskUninstall(); return 0; }
        if (arg == "/uninstall-quiet") { Installer.Uninstall(); return 0; }

        if (!Installer.IsInstalledCopy && arg != "/portable")
        {
            if (arg != "/install" && MessageBox.Show(
                "Install Language Shortcuts?\n\nIt starts with Windows and stays until you uninstall it.",
                "Language Shortcuts", MessageBoxButtons.OKCancel, MessageBoxIcon.Information) != DialogResult.OK) return 0;
            try { Installer.Install(); return 0; }
            catch (Exception e)
            {
                MessageBox.Show("The installation failed.\n\n" + e.Message, "Language Shortcuts",
                    MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
        }

        bool created;
        using (Mutex mutex = new Mutex(true, "LanguageShortcutsSingleInstance", out created))
        {
            if (!created)
            {
                Native.PostMessage(Native.FindWindow(null, Host.Title), Host.WM_SHOW_SETTINGS, IntPtr.Zero, IntPtr.Zero);
                return 0;
            }
            Host host = new Host(arg != "/background");
            Application.Run();
            GC.KeepAlive(host);
        }
        return 0;
    }

    // Checks the conversion with the real English and Thai layouts of Windows. The exit code is the number of failures.
    static int SelfTest()
    {
        IntPtr[] before = new IntPtr[64];
        int count = Native.GetKeyboardLayoutList(before.Length, before);
        IntPtr en = Native.LoadKeyboardLayout("00000409", 0x80), th = Native.LoadKeyboardLayout("0000041E", 0x80);
        LayoutPair p = new LayoutPair(en, th);
        string hello = "\u0E49\u0E33\u0E2A\u0E2A\u0E19";                     // "hello" typed on the Thai keyboard
        string sawasdee = "\u0E2A\u0E27\u0E31\u0E2A\u0E14\u0E35";            // "l;ylfu" typed on the Thai keyboard
        int failed = 0;
        if (p.IsFromA("l;ylfu") != true) failed++;
        if (p.IsFromA(hello) != false) failed++;
        if (p.IsFromA("  \r\n") != null) failed++;
        if (p.Convert("l;ylfu", true) != sawasdee) failed++;
        if (p.Convert(hello, false) != "hello") failed++;
        if (p.Convert(sawasdee + "\r\n 2024", false) != "l;ylfu\r\n 2024") failed++;
        string all = "The quick brown fox JUMPS over 13 lazy dogs!";
        if (p.Convert(p.Convert(all, true), false) != all) failed++;
        if (Settings.Problem(Settings.Shift, 'A') == null) failed++;
        if (Settings.Problem(Settings.Win | Settings.Shift, 0xC0) != null) failed++;
        foreach (IntPtr h in new[] { en, th })
            if (Array.IndexOf(before, h, 0, count) < 0) Native.UnloadKeyboardLayout(h);
        return failed;
    }
}
