# Tsundoku API server — чистый .NET 10 NativeAOT контейнер.
# Нативные Flutter клиенты (Desktop/Android) подключаются к REST API;
# UI-бандл в контейнер не входит (веб-канваса больше нет).

# --- NativeAOT build: needs clang, make and zlib headers for the ILC linker step ---
FROM mcr.microsoft.com/dotnet/sdk:10.0-alpine AS build
RUN apk add --no-cache clang build-base zlib-dev
WORKDIR /app
# csproj reads the single source of truth ../VERSION at restore time.
COPY VERSION ./
COPY MediaTracker.Server/MediaTracker.Server.csproj MediaTracker.Server/
RUN dotnet restore MediaTracker.Server/MediaTracker.Server.csproj
COPY MediaTracker.Server/ MediaTracker.Server/
RUN dotnet publish MediaTracker.Server/MediaTracker.Server.csproj -c Release -r linux-x64 -o /app/publish

# --- Final: native binary needs no runtime, only its native dependencies ---
FROM mcr.microsoft.com/dotnet/runtime-deps:10.0-alpine AS final
WORKDIR /app
COPY --from=build /app/publish .

# Headless REST API демон: без трея и UI, сеть 0.0.0.0:5000
# (--no-ui также включает привязку ко всем интерфейсам; --host фиксирует её явно).
ENV ASPNETCORE_ENVIRONMENT=Production
EXPOSE 5000
ENTRYPOINT ["./Tsundoku", "--no-ui", "--host", "0.0.0.0", "--port", "5000", "--data-dir", "/app/data"]
