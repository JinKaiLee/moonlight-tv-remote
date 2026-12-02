using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

// Handles only the custom TV client's F24 Back command. No keyboard hook,
// ordinary keystroke capture, network listener, or window-focus changes.
static class TvRemoteActions
{
    const string MutexName = "Local\\MoonlightTvRemoteActions";
    const string StopName = "Local\\MoonlightTvRemoteActionsStop";
    const int HotkeyId = 0x5456;
    static string StatePath { get { return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "tv-remote-actions.status"); } }

    internal static bool UsesBrowserBack(string processName)
    {
        switch ((processName ?? "").ToLowerInvariant())
        {
            case "brave": case "chrome": case "msedge": case "firefox":
            case "vivaldi": case "opera": case "arc": case "librewolf":
            case "explorer": return true;
            default: return false;
        }
    }

    static void Status(string message)
    {
        try { File.WriteAllText(StatePath, message + Environment.NewLine); } catch { }
    }

    [STAThread]
    static int Main(string[] args)
    {
        if (args.Length != 1) return 2;
        if (args[0] == "--self-test")
        {
            foreach (string name in new[] { "brave", "Brave", "chrome", "msedge", "firefox", "explorer" })
                if (!UsesBrowserBack(name)) throw new Exception("Browser routing failed: " + name);
            foreach (string name in new[] { "Telegram", "Unigram", "notepad", "", null })
                if (UsesBrowserBack(name)) throw new Exception("Escape routing failed");
            int expected = IntPtr.Size == 8 ? 40 : 28;
            if (Marshal.SizeOf(typeof(INPUT)) != expected) throw new Exception("Native input layout mismatch");
            File.WriteAllText(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "tv-remote-actions-tests.txt"),
                "Passed: browser/Telegram/default routing, case handling, native input layout.\r\n");
            return 0;
        }
        if (args[0] == "--stop")
        {
            try { using (var stop = EventWaitHandle.OpenExisting(StopName)) stop.Set(); }
            catch (WaitHandleCannotBeOpenedException) { }
            return 0;
        }
        if (args[0] == "--start")
        {
            try { using (Mutex.OpenExisting(MutexName)) return 0; }
            catch (WaitHandleCannotBeOpenedException) { }
            var start = new ProcessStartInfo(Application.ExecutablePath, "--serve");
            start.UseShellExecute = false;
            start.CreateNoWindow = true;
            start.WindowStyle = ProcessWindowStyle.Hidden;
            using (Process process = Process.Start(start))
            {
                for (int i = 0; i < 30; i++)
                {
                    Thread.Sleep(100);
                    if (process.HasExited) return process.ExitCode;
                    try { using (Mutex.OpenExisting(MutexName)) return 0; }
                    catch (WaitHandleCannotBeOpenedException) { }
                }
            }
            return 3;
        }
        if (args[0] != "--serve") return 2;
        bool created;
        using (var single = new Mutex(true, MutexName, out created))
        {
            if (!created) return 0;
            using (var stop = new EventWaitHandle(false, EventResetMode.ManualReset, StopName))
            using (var window = new RemoteWindow())
            using (var timer = new System.Windows.Forms.Timer())
            {
                if (!window.Register()) { Status("Could not register the TV Back command; error " + Marshal.GetLastWin32Error()); return 4; }
                stop.Reset();
                timer.Interval = 200;
                timer.Tick += delegate { if (stop.WaitOne(0)) Application.ExitThread(); };
                timer.Start();
                Status("Ready: TV Back command registered; no visible window.");
                Application.Run();
                Status("Stopped: TV Back command released.");
            }
            single.ReleaseMutex();
        }
        return 0;
    }

    sealed class RemoteWindow : NativeWindow, IDisposable
    {
        bool registered;
        public RemoteWindow() { CreateHandle(new CreateParams { Parent = new IntPtr(-3), Caption = "Moonlight TV remote actions" }); }
        public bool Register() { registered = RegisterHotKey(Handle, HotkeyId, 0x4000, 0x87); return registered; }
        protected override void WndProc(ref Message message)
        {
            if (message.Msg == 0x0312 && message.WParam.ToInt32() == HotkeyId)
            {
                try { Back(); } catch { Status("TV Back command could not reach the foreground app."); }
                return;
            }
            base.WndProc(ref message);
        }
        public void Dispose()
        {
            if (registered) UnregisterHotKey(Handle, HotkeyId);
            registered = false;
            DestroyHandle();
        }
    }

    static void Back()
    {
        IntPtr foreground = GetForegroundWindow();
        if (foreground == IntPtr.Zero) return;
        uint processId;
        GetWindowThreadProcessId(foreground, out processId);
        string name;
        using (Process process = Process.GetProcessById((int)processId)) name = process.ProcessName;
        if (UsesBrowserBack(name))
        {
            // One app command, targeted at the foreground window captured above.
            // Do not also send Escape or a second navigation command.
            if (!PostMessage(foreground, 0x0319, foreground, new IntPtr(1 << 16)))
                Status("The browser Back command could not be delivered.");
        }
        else
        {
            // Avoid directing Escape to a newly focused window after a race.
            if (GetForegroundWindow() != foreground) return;
            INPUT down = new INPUT { type = 1 };
            down.data.keyboard.wVk = 0x1B;
            INPUT up = down;
            up.data.keyboard.dwFlags = 2;
            if (SendInput(2, new[] { down, up }, Marshal.SizeOf(typeof(INPUT))) != 2)
                Status("Escape could not be delivered to the foreground app.");
        }
    }

    [StructLayout(LayoutKind.Sequential)] struct INPUT { public uint type; public INPUTUNION data; }
    [StructLayout(LayoutKind.Explicit)] struct INPUTUNION
    {
        [FieldOffset(0)] public KEYBDINPUT keyboard;
        [FieldOffset(0)] public MOUSEINPUT mouse;
        [FieldOffset(0)] public HARDWAREINPUT hardware;
    }
    [StructLayout(LayoutKind.Sequential)] struct KEYBDINPUT { public ushort wVk, wScan; public uint dwFlags, time; public UIntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)] struct MOUSEINPUT { public int dx, dy; public uint mouseData, dwFlags, time; public UIntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)] struct HARDWAREINPUT { public uint uMsg; public ushort wParamL, wParamH; }
    [DllImport("user32.dll", SetLastError = true)] static extern bool RegisterHotKey(IntPtr window, int id, uint modifiers, uint key);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr window, int id);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint processId);
    [DllImport("user32.dll", SetLastError = true)] static extern bool PostMessage(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint count, INPUT[] inputs, int size);
}
