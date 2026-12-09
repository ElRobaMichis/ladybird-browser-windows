# Embeds an application icon in a Windows executable that has none.
#
# Ladybird gives Ladybird.exe an icon of its own since December 2026 (UI/ladybird.rc.in); releases cut before
# that have none, so a pinned taskbar item, Explorer and Task Manager show a generic one. For those, this stores
# the given square PNG images, unchanged, as the executable's icon resource (RT_GROUP_ICON 1), with the Windows
# resource update API. Pass the same hand-drawn images of each size that upstream packs into its icon.
#
# An executable that already has an icon is left alone: writing a second icon would replace the RT_ICON images
# that its own icon refers to by number, and Windows would then stretch the wrong image to each size.

param(
    [Parameter(Mandatory)] [string] $Exe,
    [Parameter(Mandatory)] [string[]] $Images
)

$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class ExeIconResource
{
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr BeginUpdateResource(string fileName, bool deleteExistingResources);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool UpdateResource(IntPtr update, IntPtr type, IntPtr name, ushort language, byte[] data, uint size);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool EndUpdateResource(IntPtr update, bool discard);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr LoadLibraryEx(string fileName, IntPtr reserved, uint flags);
    [DllImport("kernel32.dll")]
    static extern bool FreeLibrary(IntPtr module);

    delegate bool EnumResNameProc(IntPtr module, IntPtr type, IntPtr name, IntPtr param);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool EnumResourceNames(IntPtr module, IntPtr type, EnumResNameProc callback, IntPtr param);

    const int RT_ICON = 3;
    const int RT_GROUP_ICON = 14;
    const uint LOAD_LIBRARY_AS_DATAFILE = 0x2;

    static Exception Failure()
    {
        return new InvalidOperationException("Windows error " + Marshal.GetLastWin32Error());
    }

    // images: PNG-encoded icon images (supported in icon resources since Windows Vista), sizes: their sizes.
    public static void Set(string exe, byte[][] images, int[] sizes)
    {
        IntPtr update = BeginUpdateResource(exe, false);
        if (update == IntPtr.Zero)
            throw Failure();

        bool done = false;
        try {
            // GRPICONDIR followed by one GRPICONDIRENTRY per image, which refers to the RT_ICON resource by id.
            byte[] group = new byte[6 + 14 * images.Length];
            BitConverter.GetBytes((ushort)0).CopyTo(group, 0);             // reserved
            BitConverter.GetBytes((ushort)1).CopyTo(group, 2);             // type: icon
            BitConverter.GetBytes((ushort)images.Length).CopyTo(group, 4); // image count
            for (int i = 0; i < images.Length; i++) {
                ushort id = (ushort)(i + 1);
                if (!UpdateResource(update, (IntPtr)RT_ICON, (IntPtr)id, 0, images[i], (uint)images[i].Length))
                    throw Failure();
                int entry = 6 + 14 * i;
                group[entry + 0] = (byte)(sizes[i] >= 256 ? 0 : sizes[i]); // width (0 means 256)
                group[entry + 1] = (byte)(sizes[i] >= 256 ? 0 : sizes[i]); // height
                group[entry + 2] = 0;                                      // palette colors
                group[entry + 3] = 0;                                      // reserved
                BitConverter.GetBytes((ushort)1).CopyTo(group, entry + 4);  // color planes
                BitConverter.GetBytes((ushort)32).CopyTo(group, entry + 6); // bits per pixel
                BitConverter.GetBytes((uint)images[i].Length).CopyTo(group, entry + 8);
                BitConverter.GetBytes(id).CopyTo(group, entry + 12);
            }
            if (!UpdateResource(update, (IntPtr)RT_GROUP_ICON, (IntPtr)1, 0, group, (uint)group.Length))
                throw Failure();
            done = true;
        } finally {
            if (!EndUpdateResource(update, !done) && done)
                throw Failure();
        }
    }

    // The number of icons (RT_GROUP_ICON resources) in the executable, whatever their names.
    public static int Count(string exe)
    {
        IntPtr module = LoadLibraryEx(exe, IntPtr.Zero, LOAD_LIBRARY_AS_DATAFILE);
        if (module == IntPtr.Zero)
            throw Failure();
        try {
            int count = 0;
            EnumResourceNames(module, (IntPtr)RT_GROUP_ICON, (m, t, n, p) => { count++; return true; }, IntPtr.Zero);
            return count;
        } finally {
            FreeLibrary(module);
        }
    }
}
'@

$Exe = (Resolve-Path $Exe).Path
$existing = [ExeIconResource]::Count($Exe)
if ($existing -gt 0) {
    Write-Host "$(Split-Path -Leaf $Exe) already has an icon of its own; leaving it unchanged"
    return
}

# The size of each image comes from its PNG header, so the images are stored exactly as drawn.
$entries = foreach ($path in $Images) {
    $bytes = [System.IO.File]::ReadAllBytes((Resolve-Path $path).Path)
    $isPng = $bytes.Length -ge 24 -and $bytes[0] -eq 0x89 -and $bytes[1] -eq 0x50 -and $bytes[2] -eq 0x4E -and $bytes[3] -eq 0x47
    if (-not $isPng) { throw "$path is not a PNG image" }
    $width = ([int]$bytes[16] -shl 24) -bor ([int]$bytes[17] -shl 16) -bor ([int]$bytes[18] -shl 8) -bor [int]$bytes[19]
    $height = ([int]$bytes[20] -shl 24) -bor ([int]$bytes[21] -shl 16) -bor ([int]$bytes[22] -shl 8) -bor [int]$bytes[23]
    if ($width -ne $height -or $width -gt 256) { throw "$path is ${width}x${height}, but an icon image is square and at most 256 pixels wide" }
    [pscustomobject]@{ Size = $width; Bytes = $bytes }
}
$entries = @($entries | Sort-Object Size)

# Indexed, not $entries.Bytes: PowerShell would flatten the byte arrays into one.
$bytes = New-Object 'byte[][]' $entries.Count
for ($i = 0; $i -lt $entries.Count; $i++) { $bytes[$i] = $entries[$i].Bytes }
[ExeIconResource]::Set($Exe, $bytes, [int[]] @($entries.Size))
if ([ExeIconResource]::Count($Exe) -ne 1) { throw "$Exe does not have exactly one icon after embedding it" }
Write-Host "Embedded an icon of sizes $(($entries.Size) -join ', ') in $(Split-Path -Leaf $Exe)"
