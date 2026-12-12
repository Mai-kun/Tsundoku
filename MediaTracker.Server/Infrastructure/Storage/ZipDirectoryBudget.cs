using System.Buffers.Binary;

namespace MediaTracker.Server.Infrastructure.Storage;

internal static class ZipDirectoryBudget
{
    private const int FooterSize = 22;
    private const int LocatorSize = 20;
    private const int Zip64FooterSize = 56;
    private const int EntrySize = 46;
    internal const int MaxMetadataBytes = 32 * 1024 * 1024;

    // ZipArchive materializes the entire central directory on its first Entries access.
    // Read only fixed-size headers first and enforce the actual, rather than declared, count.
    internal static void Validate(Stream stream, int maxEntries, CancellationToken ct = default)
    {
        var savedPosition = stream.Position;
        try
        {
            var tail = new byte[(int)Math.Min(stream.Length, FooterSize + ushort.MaxValue)];
            stream.Position = stream.Length - tail.Length;
            stream.ReadExactly(tail);
            var index = tail.Length - FooterSize;
            while (index >= 0 && (U32(tail, index) != 0x06054b50 ||
                       U16(tail, index + 20) != tail.Length - index - FooterSize))
            {
                index--;
            }
            if (index < 0) throw Invalid();

            var footer = tail.AsSpan(index);
            if (U16(footer, 4) != 0 || U16(footer, 6) != 0 || U16(footer, 8) != U16(footer, 10))
            {
                throw Invalid();
            }
            var end = (ulong)(stream.Length - tail.Length + index);
            ulong count = U16(footer, 10);
            ulong size = U32(footer, 12);
            ulong offset = U32(footer, 16);
            if (count == ushort.MaxValue || size == uint.MaxValue || offset == uint.MaxValue)
            {
                if (end < LocatorSize) throw Invalid();
                Span<byte> locator = stackalloc byte[LocatorSize];
                stream.Position = (long)end - LocatorSize;
                stream.ReadExactly(locator);
                var zip64Offset = U64(locator, 8);
                if (U32(locator, 0) != 0x07064b50 || U32(locator, 4) != 0 || U32(locator, 16) != 1 ||
                    end < LocatorSize + Zip64FooterSize || zip64Offset > end - LocatorSize - Zip64FooterSize)
                {
                    throw Invalid();
                }
                Span<byte> zip64 = stackalloc byte[Zip64FooterSize];
                stream.Position = (long)zip64Offset;
                stream.ReadExactly(zip64);
                if (U32(zip64, 0) != 0x06064b50 || U64(zip64, 4) != end - LocatorSize - zip64Offset - 12 ||
                    U32(zip64, 16) != 0 || U32(zip64, 20) != 0 || U64(zip64, 24) != U64(zip64, 32))
                {
                    throw Invalid();
                }
                count = U64(zip64, 32);
                size = U64(zip64, 40);
                offset = U64(zip64, 48);
                end = zip64Offset;
            }
            if (count > (ulong)maxEntries || size > MaxMetadataBytes || offset > end || size != end - offset)
            {
                throw Invalid();
            }
            stream.Position = (long)offset;
            Span<byte> entry = stackalloc byte[EntrySize];
            for (ulong i = 0; i < count; i++)
            {
                ct.ThrowIfCancellationRequested();
                if (end - (ulong)stream.Position < EntrySize) throw Invalid();
                stream.ReadExactly(entry);
                var variableSize = (ulong)(U16(entry, 28) + U16(entry, 30) + U16(entry, 32));
                if (U32(entry, 0) != 0x02014b50 || variableSize > end - (ulong)stream.Position)
                {
                    throw Invalid();
                }
                stream.Position += (long)variableSize;
            }
            if ((ulong)stream.Position != end) throw Invalid();
        }
        finally
        {
            stream.Position = savedPosition;
        }
    }

    private static InvalidDataException Invalid() =>
        new("The ZIP central directory is invalid or exceeds its metadata or entry limit.");

    private static ushort U16(ReadOnlySpan<byte> bytes, int offset) =>
        BinaryPrimitives.ReadUInt16LittleEndian(bytes[offset..]);
    private static uint U32(ReadOnlySpan<byte> bytes, int offset) =>
        BinaryPrimitives.ReadUInt32LittleEndian(bytes[offset..]);
    private static ulong U64(ReadOnlySpan<byte> bytes, int offset) =>
        BinaryPrimitives.ReadUInt64LittleEndian(bytes[offset..]);
}
