// Add a paper size (form) to the Windows print server's forms database.
using System;
using System.Runtime.InteropServices;

public static class Forms
{
    [StructLayout(LayoutKind.Sequential)] struct SIZEL { public int cx, cy; }
    [StructLayout(LayoutKind.Sequential)] struct RECTL { public int left, top, right, bottom; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct FORM_INFO_1 { public int Flags; public string pName; public SIZEL Size; public RECTL ImageableArea; }

    [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool OpenPrinter(string n, out IntPtr h, IntPtr d);
    [DllImport("winspool.drv", SetLastError = true)] static extern bool ClosePrinter(IntPtr h);
    [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool AddForm(IntPtr h, int level, ref FORM_INFO_1 f);
    [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool SetForm(IntPtr h, string name, int level, ref FORM_INFO_1 f);

    // Sizes in thousandths of a millimetre.
    public static string Add(string printer, string name, int widthUm, int heightUm)
    {
        IntPtr h;
        if (!OpenPrinter(printer, out h, IntPtr.Zero)) throw new Exception("OpenPrinter failed " + Marshal.GetLastWin32Error());
        try
        {
            var f = new FORM_INFO_1 { Flags = 0, pName = name };
            f.Size.cx = widthUm; f.Size.cy = heightUm;
            f.ImageableArea.right = widthUm; f.ImageableArea.bottom = heightUm;
            if (AddForm(h, 1, ref f)) return "added";
            int err = Marshal.GetLastWin32Error();
            if (err == 80 || err == 1902) { if (SetForm(h, name, 1, ref f)) return "updated"; err = Marshal.GetLastWin32Error(); }
            throw new Exception("AddForm failed " + err);
        }
        finally { ClosePrinter(h); }
    }
}
