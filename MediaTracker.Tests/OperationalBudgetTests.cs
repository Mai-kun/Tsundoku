using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using FluentAssertions;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.System.Updates;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;
using MediaTracker.Server.Infrastructure.Security;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class OperationalBudgetTests
{
    [Theory]
    [InlineData(3)]
    [InlineData(65536)]
    public void ZipPreflightPermitsOrdinaryAndZip64Directories(int entries)
    {
        using var backing = new MemoryStream();
        using (var zip = new ZipArchive(backing, ZipArchiveMode.Create, leaveOpen: true))
        {
            for (var index = 0; index < entries; index++) zip.CreateEntry($"media/{index}.webp");
        }

        backing.Position = Math.Min(17, backing.Length);
        ZipDirectoryBudget.Validate(backing, entries);
        backing.Position.Should().Be(17);
        var overBudget = () => ZipDirectoryBudget.Validate(backing, entries - 1);
        overBudget.Should().Throw<InvalidDataException>();
    }
}
