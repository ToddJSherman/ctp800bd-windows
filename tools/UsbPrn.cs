// Two-way raw talk to a USB printer class device (usbprint.sys), bypassing the spooler.
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;
using Microsoft.Win32.SafeHandles;

public static class UsbPrn
{
    static readonly Guid UsbPrintGuid = new Guid("28d78fad-5a12-11d1-ae5b-0000f803a8c2");

    [StructLayout(LayoutKind.Sequential)]
    struct SP_DEVICE_INTERFACE_DATA { public int cbSize; public Guid InterfaceClassGuid; public int Flags; public IntPtr Reserved; }

    [DllImport("setupapi.dll", SetLastError = true)]
    static extern IntPtr SetupDiGetClassDevs(ref Guid g, IntPtr e, IntPtr h, int flags);
    [DllImport("setupapi.dll", SetLastError = true)]
    static extern bool SetupDiEnumDeviceInterfaces(IntPtr s, IntPtr d, ref Guid g, int i, ref SP_DEVICE_INTERFACE_DATA did);
    [DllImport("setupapi.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool SetupDiGetDeviceInterfaceDetail(IntPtr s, ref SP_DEVICE_INTERFACE_DATA did, IntPtr buf, int size, out int req, IntPtr dev);
    [DllImport("setupapi.dll")]
    static extern bool SetupDiDestroyDeviceInfoList(IntPtr s);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern SafeFileHandle CreateFile(string n, uint acc, uint share, IntPtr sa, uint disp, uint flags, IntPtr t);

    public static List<string> Paths()
    {
        var list = new List<string>();
        Guid g = UsbPrintGuid;
        IntPtr set = SetupDiGetClassDevs(ref g, IntPtr.Zero, IntPtr.Zero, 0x12); // PRESENT | DEVICEINTERFACE
        try
        {
            for (int i = 0; ; i++)
            {
                var did = new SP_DEVICE_INTERFACE_DATA(); did.cbSize = Marshal.SizeOf(did);
                if (!SetupDiEnumDeviceInterfaces(set, IntPtr.Zero, ref g, i, ref did)) break;
                int req; SetupDiGetDeviceInterfaceDetail(set, ref did, IntPtr.Zero, 0, out req, IntPtr.Zero);
                IntPtr buf = Marshal.AllocHGlobal(req);
                try
                {
                    Marshal.WriteInt32(buf, 8); // cbSize on x64
                    if (SetupDiGetDeviceInterfaceDetail(set, ref did, buf, req, out req, IntPtr.Zero))
                        list.Add(Marshal.PtrToStringUni(new IntPtr(buf.ToInt64() + 4)));
                }
                finally { Marshal.FreeHGlobal(buf); }
            }
        }
        finally { SetupDiDestroyDeviceInfoList(set); }
        return list;
    }

    // Write bytes, then collect whatever comes back within timeoutMs.
    public static byte[] Query(string path, byte[] send, int timeoutMs)
    {
        using (var h = CreateFile(path, 0xC0000000, 3, IntPtr.Zero, 3, 0x40000000, IntPtr.Zero)) // RW, share RW, OPEN_EXISTING, OVERLAPPED
        {
            if (h.IsInvalid) throw new Exception("CreateFile failed " + Marshal.GetLastWin32Error());
            using (var fs = new System.IO.FileStream(h, System.IO.FileAccess.ReadWrite, 1, true))
            {
                if (send != null && send.Length > 0) { fs.Write(send, 0, send.Length); fs.Flush(); }
                var got = new List<byte>();
                var deadline = DateTime.UtcNow.AddMilliseconds(timeoutMs);
                var buf = new byte[512];
                while (DateTime.UtcNow < deadline)
                {
                    var ar = fs.BeginRead(buf, 0, buf.Length, null, null);
                    int left = (int)Math.Max(1, (deadline - DateTime.UtcNow).TotalMilliseconds);
                    if (!ar.AsyncWaitHandle.WaitOne(left)) { break; } // handle disposal cancels the pending read
                    int n = fs.EndRead(ar);
                    if (n > 0) { for (int i = 0; i < n; i++) got.Add(buf[i]); deadline = DateTime.UtcNow.AddMilliseconds(300); }
                    else Thread.Sleep(50);
                }
                return got.ToArray();
            }
        }
    }
}
