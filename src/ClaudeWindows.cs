using System; using System.Text; using System.Runtime.InteropServices; using System.Collections.Generic;
[ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IPropertyStore {
  int GetCount(out uint c); int GetAt(uint i, out PropertyKey k); int GetValue(ref PropertyKey k, out PropVariant v);
  int SetValue(ref PropertyKey k, ref PropVariant v); int Commit(); }
[StructLayout(LayoutKind.Sequential)] public struct PropertyKey { public Guid fmtid; public uint pid; }
[StructLayout(LayoutKind.Explicit, Size=24)] public struct PropVariant { [FieldOffset(0)] public ushort vt; [FieldOffset(8)] public IntPtr p; }
public class ClaudeWindows {
  public delegate bool EW(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumWindows(EW cb, IntPtr p);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint c);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
  [DllImport("shell32.dll")] static extern int SHGetPropertyStoreForWindow(IntPtr h, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out IPropertyStore ps);
  static void Put(IPropertyStore ps, uint pid, string val) {
    var k = new PropertyKey { fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"), pid = pid };
    var v = new PropVariant { vt = 31, p = Marshal.StringToCoTaskMemUni(val) };
    ps.SetValue(ref k, ref v); Marshal.FreeCoTaskMem(v.p); }
  public static List<IntPtr> FindWindows(uint target) {
    var l = new List<IntPtr>();
    EnumWindows((h, p) => {
      uint pid; GetWindowThreadProcessId(h, out pid);
      if (pid != target) return true;
      var t = new StringBuilder(256); GetWindowText(h, t, 256);
      var c = new StringBuilder(256); GetClassName(h, c, 256);
      if (c.ToString() == "Chrome_WidgetWin_1" && t.ToString() == "Claude" && GetWindow(h, 4) == IntPtr.Zero) l.Add(h);
      return true; }, IntPtr.Zero);
    return l; }
  public static void BringToFront(IntPtr h) {
    if (IsIconic(h)) ShowWindow(h, 9);
    keybd_event(0x12, 0, 0, UIntPtr.Zero); SetForegroundWindow(h); keybd_event(0x12, 0, 2, UIntPtr.Zero); }
  public static int SetTaskbarIdentity(IntPtr h, string id, string cmd, string icon, string name) {
    var iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"); IPropertyStore ps;
    int hr = SHGetPropertyStoreForWindow(h, ref iid, out ps); if (hr != 0) return hr;
    Put(ps, 2, cmd); Put(ps, 3, icon); Put(ps, 4, name); Put(ps, 5, id); ps.Commit();
    Marshal.ReleaseComObject(ps); return 0; }
}
