# --- NativeAOT build: needs clang, make and zlib headers for the ILC linker step ---
FROM mcr.microsoft.com/dotnet/sdk:10.0@sha256:aff8e56307cc2389d1b07d60a2d9512402361d445be6e24630e1edf89ae50bcd AS build
RUN apt-get update && apt-get install -y --no-install-recommends clang build-essential zlib1g-dev
WORKDIR /app
# csproj reads the single source of truth ../VERSION at restore time.
COPY VERSION ./
COPY MediaTracker.Server/MediaTracker.Server.csproj MediaTracker.Server/
COPY MediaTracker.Generators/MediaTracker.Generators.csproj MediaTracker.Generators/
RUN dotnet restore MediaTracker.Server/MediaTracker.Server.csproj
COPY .editorconfig ./
COPY MediaTracker.Server/ MediaTracker.Server/
COPY MediaTracker.Generators/ MediaTracker.Generators/
RUN dotnet publish MediaTracker.Server/MediaTracker.Server.csproj -c Release -r linux-x64 -o /app/publish
RUN dotnet run --no-launch-profile --project MediaTracker.Server/MediaTracker.Server.csproj -c Release -p:PublishAot=false -- --export-openapi /app/publish/openapi.json

# --- Final: native binary needs no runtime, only its native dependencies ---
FROM mcr.microsoft.com/dotnet/runtime-deps:10.0@sha256:b1a0b1e8116082810ca5962a25a5fbbbc5c1254562305454f6747122dbf25545 AS final
RUN apt-get update && apt-get install -y --no-install-recommends wget && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/publish .
RUN install -d -o app -g app /app/data
USER $APP_UID

# По умолчанию headless-сервер слушает 0.0.0.0:5000.
ENV ASPNETCORE_ENVIRONMENT=Production
EXPOSE 5000
ENTRYPOINT ["./Tsundoku", "--no-ui", "--data-dir", "/app/data"]
