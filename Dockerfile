# --- NativeAOT build: needs clang, make and zlib headers for the ILC linker step ---
# The UI ships separately as the Flutter desktop/mobile client; the container
# serves only the Tsundoku API.
FROM mcr.microsoft.com/dotnet/sdk:10.0-alpine AS build
RUN apk add --no-cache clang build-base zlib-dev
WORKDIR /app
COPY MediaTracker.Server/MediaTracker.Server.csproj MediaTracker.Server/
RUN dotnet restore MediaTracker.Server/MediaTracker.Server.csproj
COPY MediaTracker.Server/ MediaTracker.Server/
RUN dotnet publish MediaTracker.Server/MediaTracker.Server.csproj -c Release -r linux-x64 -o /app/publish

# --- Final: native binary needs no runtime, only its native dependencies ---
FROM mcr.microsoft.com/dotnet/runtime-deps:10.0-alpine AS final
WORKDIR /app
COPY --from=build /app/publish .
RUN mkdir -p /app/data/covers /app/data/media /app/data/logs
ENV HEADLESS=true
ENV ASPNETCORE_URLS=http://+:5000
EXPOSE 5000
ENTRYPOINT ["./Tsundoku"]
