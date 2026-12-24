using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

namespace ParaView.Win7
{
    /// <summary>PE headers and import/delay-import information needed by the Win7 checks.</summary>
    public sealed class PeInfo
    {
        public string Path { get; set; }
        public bool IsPe { get; set; }
        public bool Is64Bit { get; set; }
        public bool IsDll { get; set; }
        public int Machine { get; set; }
        public int Subsystem { get; set; }
        public int MajorSubsystemVersion { get; set; }
        public int MinorSubsystemVersion { get; set; }
        public int MajorOperatingSystemVersion { get; set; }
        public int MinorOperatingSystemVersion { get; set; }
        public uint ImageBase32 { get; set; }
        public ulong ImageBase64 { get; set; }
        public List<string> Imports { get; set; }
        public Dictionary<string, List<string>> ImportedFunctions { get; set; }
        public List<string> DelayImports { get; set; }
        public Dictionary<string, List<string>> DelayImportedFunctions { get; set; }

        public PeInfo()
        {
            Imports = new List<string>();
            ImportedFunctions = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);
            DelayImports = new List<string>();
            DelayImportedFunctions = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);
        }
    }

    /// <summary>
    /// Minimal PE32/PE32+ reader. It intentionally reads only what is needed to
    /// validate Windows 7 compatibility and collect runtime DLL dependencies.
    /// </summary>
    public static class PeReader
    {
        private sealed class Section
        {
            public uint VirtualAddress;
            public uint VirtualSize;
            public uint RawSize;
            public uint RawPointer;
        }

        private const ushort MachineAmd64 = 0x8664;
        private const uint Pe32PlusMagic = 0x20b;

        public static PeInfo Read(string path)
        {
            if (String.IsNullOrWhiteSpace(path))
                throw new ArgumentException("A PE path is required.", "path");

            var info = new PeInfo { Path = System.IO.Path.GetFullPath(path) };
            using (var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
            using (var reader = new BinaryReader(stream, Encoding.ASCII, leaveOpen: false))
            {
                if (stream.Length < 0x40)
                    return info;

                stream.Position = 0;
                if (reader.ReadUInt16() != 0x5a4d) // MZ
                    return info;

                stream.Position = 0x3c;
                uint peOffset = reader.ReadUInt32();
                if ((ulong)peOffset + 24UL > (ulong)stream.Length)
                    return info;

                stream.Position = peOffset;
                if (reader.ReadUInt32() != 0x00004550) // PE\0\0
                    return info;

                info.IsPe = true;
                info.Machine = reader.ReadUInt16();
                reader.ReadUInt16(); // NumberOfSections
                reader.ReadUInt32(); // TimeDateStamp
                reader.ReadUInt32(); // PointerToSymbolTable
                reader.ReadUInt32(); // NumberOfSymbols
                ushort optionalHeaderSize = reader.ReadUInt16();
                ushort characteristics = reader.ReadUInt16();
                info.IsDll = (characteristics & 0x2000) != 0;

                long optionalStart = stream.Position;
                if (optionalHeaderSize < 2 || optionalStart + optionalHeaderSize > stream.Length)
                    return info;

                ushort magic = reader.ReadUInt16();
                if (magic != Pe32PlusMagic && magic != 0x10b)
                    return info;

                info.Is64Bit = magic == Pe32PlusMagic;
                if (info.Is64Bit)
                {
                    stream.Position = optionalStart + 24;
                    info.ImageBase64 = reader.ReadUInt64();
                    stream.Position = optionalStart + 40;
                    info.MajorOperatingSystemVersion = reader.ReadUInt16();
                    info.MinorOperatingSystemVersion = reader.ReadUInt16();
                    reader.ReadUInt16(); // MajorImageVersion
                    reader.ReadUInt16(); // MinorImageVersion
                    info.MajorSubsystemVersion = reader.ReadUInt16();
                    info.MinorSubsystemVersion = reader.ReadUInt16();
                    stream.Position = optionalStart + 68;
                    info.Subsystem = reader.ReadUInt16();
                }
                else
                {
                    stream.Position = optionalStart + 24;
                    info.ImageBase32 = reader.ReadUInt32();
                    stream.Position = optionalStart + 40;
                    info.MajorOperatingSystemVersion = reader.ReadUInt16();
                    info.MinorOperatingSystemVersion = reader.ReadUInt16();
                    reader.ReadUInt16(); // MajorImageVersion
                    reader.ReadUInt16(); // MinorImageVersion
                    info.MajorSubsystemVersion = reader.ReadUInt16();
                    info.MinorSubsystemVersion = reader.ReadUInt16();
                    stream.Position = optionalStart + 68;
                    info.Subsystem = reader.ReadUInt16();
                }

                int dataDirectoryCountOffset = info.Is64Bit ? 108 : 92;
                int dataDirectoryOffset = info.Is64Bit ? 112 : 96;
                if (dataDirectoryCountOffset + 4 > optionalHeaderSize)
                    return info;

                stream.Position = optionalStart + dataDirectoryCountOffset;
                uint dataDirectoryCount = reader.ReadUInt32();

                uint exportDirectoryRva = 0;
                uint exportDirectorySize = 0;
                uint importDirectoryRva = 0;
                uint importDirectorySize = 0;
                uint delayImportDirectoryRva = 0;
                uint delayImportDirectorySize = 0;

                if (dataDirectoryCount > 0 && dataDirectoryOffset + 8 <= optionalHeaderSize)
                {
                    stream.Position = optionalStart + dataDirectoryOffset;
                    exportDirectoryRva = reader.ReadUInt32();
                    exportDirectorySize = reader.ReadUInt32();
                }
                if (dataDirectoryCount > 1 && dataDirectoryOffset + 16 <= optionalHeaderSize)
                {
                    stream.Position = optionalStart + dataDirectoryOffset + 8;
                    importDirectoryRva = reader.ReadUInt32();
                    importDirectorySize = reader.ReadUInt32();
                }
                if (dataDirectoryCount > 13 && dataDirectoryOffset + 112 <= optionalHeaderSize)
                {
                    stream.Position = optionalStart + dataDirectoryOffset + 104;
                    delayImportDirectoryRva = reader.ReadUInt32();
                    delayImportDirectorySize = reader.ReadUInt32();
                }

                // The section table follows the complete optional header, not
                // the smaller header size used by PE32 vs PE32+.
                uint sectionTableOffset = (uint)(optionalStart + optionalHeaderSize);
                stream.Position = peOffset + 20 + 2; // NumberOfSections field in COFF header
                ushort sectionCount = 0;
                stream.Position = peOffset + 6;
                sectionCount = reader.ReadUInt16();
                stream.Position = peOffset + 20;
                ushort actualOptionalSize = reader.ReadUInt16();
                sectionTableOffset = (uint)peOffset + 24u + actualOptionalSize;

                var sections = new List<Section>();
                for (int i = 0; i < sectionCount; i++)
                {
                    long sectionOffset = sectionTableOffset + i * 40L;
                    if (sectionOffset + 40 > stream.Length)
                        break;
                    stream.Position = sectionOffset + 8;
                    var section = new Section();
                    section.VirtualSize = reader.ReadUInt32();
                    section.VirtualAddress = reader.ReadUInt32();
                    section.RawSize = reader.ReadUInt32();
                    section.RawPointer = reader.ReadUInt32();
                    sections.Add(section);
                }

                var context = new ParseContext
                {
                    Stream = stream,
                    Reader = reader,
                    Info = info,
                    Sections = sections,
                    SizeOfHeaders = ReadUInt32At(stream, reader, optionalStart + (info.Is64Bit ? 60 : 60))
                };

                if (importDirectoryRva != 0)
                    ReadImportDirectory(context, importDirectoryRva, false);
                if (delayImportDirectoryRva != 0)
                    ReadImportDirectory(context, delayImportDirectoryRva, true);
            }

            return info;
        }

        private sealed class ParseContext
        {
            public FileStream Stream;
            public BinaryReader Reader;
            public PeInfo Info;
            public List<Section> Sections;
            public uint SizeOfHeaders;
        }

        private static uint ReadUInt32At(FileStream stream, BinaryReader reader, long offset)
        {
            if (offset < 0 || offset + 4 > stream.Length)
                return 0;
            long saved = stream.Position;
            stream.Position = offset;
            uint value = reader.ReadUInt32();
            stream.Position = saved;
            return value;
        }

        private static bool RvaToOffset(ParseContext context, uint rva, out long offset)
        {
            offset = 0;
            if (rva < context.SizeOfHeaders && rva < context.Stream.Length)
            {
                offset = rva;
                return true;
            }

            foreach (Section section in context.Sections)
            {
                uint size = Math.Max(section.VirtualSize, section.RawSize);
                if (rva >= section.VirtualAddress &&
                    rva < section.VirtualAddress + size)
                {
                    uint delta = rva - section.VirtualAddress;
                    if (delta >= section.RawSize)
                        return false;
                    long candidate = (long)section.RawPointer + delta;
                    if (candidate >= context.Stream.Length)
                        return false;
                    offset = candidate;
                    return true;
                }
            }
            return false;
        }

        private static string ReadAsciiZ(ParseContext context, uint rva)
        {
            long offset;
            if (!RvaToOffset(context, rva, out offset))
                return null;

            context.Stream.Position = offset;
            var bytes = new List<byte>(64);
            while (context.Stream.Position < context.Stream.Length && bytes.Count < 4096)
            {
                byte value = context.Reader.ReadByte();
                if (value == 0)
                    break;
                bytes.Add(value);
            }
            return Encoding.ASCII.GetString(bytes.ToArray());
        }

        private static void AddFunction(PeInfo info, bool delayed, string module, string function)
        {
            if (String.IsNullOrEmpty(module))
                return;

            var modules = delayed ? info.DelayImports : info.Imports;
            var functions = delayed ? info.DelayImportedFunctions : info.ImportedFunctions;

            if (!functions.ContainsKey(module))
            {
                modules.Add(module);
                functions[module] = new List<string>();
            }
            if (!String.IsNullOrEmpty(function) && !functions[module].Contains(function))
                functions[module].Add(function);
        }

        private static void ReadImportDirectory(ParseContext context, uint directoryRva, bool delayed)
        {
            long directoryOffset;
            if (!RvaToOffset(context, directoryRva, out directoryOffset))
                return;

            int descriptorSize = delayed ? 32 : 20;
            int maxDescriptors = 65536;

            for (int i = 0; i < maxDescriptors; i++)
            {
                long descriptorOffset = directoryOffset + (long)i * descriptorSize;
                if (descriptorOffset + descriptorSize > context.Stream.Length)
                    break;

                context.Stream.Position = descriptorOffset;
                uint attributes = 0;
                uint nameRva = 0;
                uint nameTableRva = 0;
                uint firstThunk = 0;

                if (delayed)
                {
                    attributes = context.Reader.ReadUInt32();
                    nameRva = context.Reader.ReadUInt32();
                    context.Reader.ReadUInt32(); // ModuleHandleRVA
                    firstThunk = context.Reader.ReadUInt32(); // ImportAddressTableRVA
                    nameTableRva = context.Reader.ReadUInt32();
                    context.Reader.ReadUInt32(); // BoundImportAddressTableRVA
                    context.Reader.ReadUInt32(); // UnloadImportAddressTableRVA
                    uint timestamp = context.Reader.ReadUInt32();
                    if (attributes == 0 && nameRva == 0 && firstThunk == 0 &&
                        nameTableRva == 0 && timestamp == 0)
                        break;
                }
                else
                {
                    uint originalFirstThunk = context.Reader.ReadUInt32();
                    context.Reader.ReadUInt32(); // TimeDateStamp
                    context.Reader.ReadUInt32(); // ForwarderChain
                    nameRva = context.Reader.ReadUInt32();
                    firstThunk = context.Reader.ReadUInt32();
                    nameTableRva = originalFirstThunk;
                    if (originalFirstThunk == 0 && nameRva == 0 && firstThunk == 0)
                        break;
                }

                if (delayed && nameRva != 0 && (attributes & 1) == 0)
                {
                    ulong imageBase = context.Info.Is64Bit
                        ? context.Info.ImageBase64
                        : context.Info.ImageBase32;
                    if (nameRva >= imageBase)
                        nameRva -= (uint)imageBase;
                }
                if (delayed && nameTableRva != 0 && (attributes & 1) == 0)
                {
                    ulong imageBase = context.Info.Is64Bit
                        ? context.Info.ImageBase64
                        : context.Info.ImageBase32;
                    if (nameTableRva >= imageBase)
                        nameTableRva -= (uint)imageBase;
                }

                string moduleName = ReadAsciiZ(context, nameRva);
                if (String.IsNullOrEmpty(moduleName))
                    continue;

                AddFunction(context.Info, delayed, moduleName, null);

                uint thunkRva = nameTableRva != 0 ? nameTableRva : firstThunk;
                if (thunkRva == 0)
                    continue;

                long thunkOffset;
                if (!RvaToOffset(context, thunkRva, out thunkOffset))
                    continue;

                int pointerSize = context.Info.Is64Bit ? 8 : 4;
                ulong ordinalMask = context.Info.Is64Bit
                    ? 0x8000000000000000UL
                    : 0x0000000080000000UL;

                for (int j = 0; j < 65536; j++)
                {
                    long entryOffset = thunkOffset + (long)j * pointerSize;
                    if (entryOffset + pointerSize > context.Stream.Length)
                        break;

                    context.Stream.Position = entryOffset;
                    ulong entry = context.Info.Is64Bit
                        ? context.Reader.ReadUInt64()
                        : context.Reader.ReadUInt32();
                    if (entry == 0)
                        break;

                    if ((entry & ordinalMask) != 0)
                    {
                        ushort ordinal = (ushort)(entry & 0xffff);
                        AddFunction(context.Info, delayed, moduleName, "#" + ordinal);
                    }
                    else
                    {
                        uint hintNameRva = (uint)(entry & 0x7fffffffUL);
                        string functionName = ReadAsciiZ(context, hintNameRva + 2);
                        AddFunction(context.Info, delayed, moduleName, functionName);
                    }
                }
            }
        }
    }
}
