#!/usr/bin/env node
/**
 * Reproducible Dev-DB seeder for Tsundoku.
 *
 * Recreates a rich demonstration database (default: data-dev/tracker.db) with:
 * - Local DB reuse if %LOCALAPPDATA%\Tsundoku\{data\,}tracker.db or dist\Tsundoku-Portable\data\tracker.db has items
 * - Full reference anime "Noragami" (covers + 2 alt covers, synopsis, alt titles, genres, studio bones,
 *   creator & staff photos, main + supporting cast with character & seiyuu photos, 12 episodes with 2/12 progress,
 *   4 gallery screenshots, related franchise entries, 6 recommendations, 4 external sources, notes, quotes)
 * - 16+ real titles across all categories & statuses (including drop reasons, Steam achievements, book ISBN/publisher)
 * - 4 custom lists (manual + smart), 30+ history events over several months, current-month calendar releases +
 *   backlog deadlines, 4 yearly goals, 3 NeedsReview items (ambiguous candidates + duplicate conflict),
 *   and warmed search cache for "Noragami".
 */

import { spawn, execFile, execFileSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import https from "node:https";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..");

function printHelp() {
  console.log(`Usage: node scripts/seed-dev-db.mjs [options]

Options:
  --data-dir <path>  Target directory for tracker.db and data/media (default: data-dev)
  --port <port>      Temporary backend port during seeding (default: 5198)
  --keep             Preserve existing <data-dir> instead of recreating from scratch
  -h, --help         Show this help message`);
}

function parseArgs(argv) {
  let dataDir = path.join(ROOT, "data-dev");
  let port = 5198;
  let keep = false;
  let help = false;
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "-h" || a === "--help") {
      help = true;
    } else if (a === "--data-dir" && argv[i + 1]) {
      dataDir = path.resolve(ROOT, argv[++i]);
    } else if (a.startsWith("--data-dir=")) {
      dataDir = path.resolve(ROOT, a.slice("--data-dir=".length));
    } else if (a === "--port" && argv[i + 1]) {
      port = Number(argv[++i]) || port;
    } else if (a.startsWith("--port=")) {
      port = Number(a.slice("--port=".length)) || port;
    } else if (a === "--keep") {
      keep = true;
    }
  }
  return { dataDir, port, keep, help };
}

const { dataDir, port, keep, help } = parseArgs(process.argv.slice(2));
if (help) {
  printHelp();
  process.exit(0);
}
const BASE_URL = `http://127.0.0.1:${port}`;
const DB_PATH = path.join(dataDir, "tracker.db");

function toSqliteDate(d = new Date()) {
  const pad = (n, len = 2) => String(n).padStart(len, "0");
  return `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())} ` +
    `${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}:${pad(d.getUTCSeconds())}.0000000`;
}

function addDays(base, days) {
  return new Date(base.getTime() + days * 86400000);
}

function upperUuid() {
  return crypto.randomUUID().toUpperCase();
}

function resolveServerCommand() {
  const portableExe = path.join(ROOT, "dist", "Tsundoku-Portable", "Tsundoku.exe");
  const portableBin = path.join(ROOT, "dist", "Tsundoku-Portable", "Tsundoku");
  if (process.platform === "win32" && fs.existsSync(portableExe)) {
    return { cmd: portableExe, args: [] };
  }
  if (process.platform !== "win32" && fs.existsSync(portableBin)) {
    return { cmd: portableBin, args: [] };
  }
  const devDll = path.join(ROOT, "MediaTracker.Server", "bin", "Release", "net10.0", "win-x64", "Tsundoku.dll");
  if (fs.existsSync(devDll)) {
    return { cmd: "dotnet", args: [devDll] };
  }
  return { cmd: "dotnet", args: ["run", "--project", path.join(ROOT, "MediaTracker.Server"), "--"] };
}

async function waitForServer(url, timeoutMs = 45000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    try {
      const res = await fetch(`${url}/api/media`);
      if (res.ok) return;
    } catch {
      // retry
    }
    await new Promise((r) => setTimeout(r, 300));
  }
  throw new Error(`Backend at ${url} did not become ready within ${timeoutMs}ms`);
}

async function stopServer(proc) {
  if (!proc || proc.killed) return;
  proc.kill("SIGTERM");
  await new Promise((resolve) => {
    const timer = setTimeout(() => {
      try { proc.kill("SIGKILL"); } catch {}
      resolve();
    }, 4000);
    proc.once("exit", () => {
      clearTimeout(timer);
      resolve();
    });
  });
}

async function apiJson(endpoint, method = "GET", body = undefined) {
  const opts = { method, headers: {} };
  if (body !== undefined) {
    opts.headers["Content-Type"] = "application/json";
    opts.body = JSON.stringify(body);
  }
  const res = await fetch(`${BASE_URL}${endpoint}`, opts);
  const txt = await res.text();
  if (!res.ok) {
    throw new Error(`${method} ${endpoint} failed (${res.status}): ${txt}`);
  }
  return txt ? JSON.parse(txt) : null;
}

function getBufferOnce(url, headers = {}, redirectsLeft = 4, timeoutMs = 10000) {
  return new Promise((resolve, reject) => {
    let parsed;
    try {
      parsed = new URL(url);
    } catch (e) {
      reject(e);
      return;
    }
    const lib = parsed.protocol === "http:" ? http : https;
    const req = lib.get(
      parsed,
      {
        headers: {
          "User-Agent": "Tsundoku-DevSeeder/1.0",
          ...headers,
        },
        timeout: timeoutMs,
      },
      (res) => {
        const status = res.statusCode || 0;
        if (status >= 300 && status < 400 && res.headers.location && redirectsLeft > 0) {
          res.resume();
          const nextUrl = new URL(res.headers.location, parsed).toString();
          getBufferOnce(nextUrl, headers, redirectsLeft - 1, timeoutMs).then(resolve, reject);
          return;
        }
        if (status < 200 || status >= 300) {
          res.resume();
          resolve(null);
          return;
        }
        const ct = String(res.headers["content-type"] || "");
        if (!ct.startsWith("image/") && !ct.includes("octet-stream")) {
          res.resume();
          resolve(null);
          return;
        }
        const chunks = [];
        res.on("data", (chunk) => chunks.push(chunk));
        res.on("end", () => {
          const buf = Buffer.concat(chunks);
          resolve(buf.length > 512 ? { buf, ct } : null);
        });
        res.on("error", reject);
      }
    );
    req.on("timeout", () => {
      req.destroy(new Error("Request timeout"));
    });
    req.on("error", reject);
  });
}

function detectImageContentType(buf) {
  if (!buf || buf.length <= 512) return null;
  if (buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return "image/jpeg";
  if (buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4e && buf[3] === 0x47) return "image/png";
  if (
    buf.subarray(0, 4).toString("ascii") === "RIFF" &&
    buf.subarray(8, 12).toString("ascii") === "WEBP"
  ) {
    return "image/webp";
  }
  return null;
}

async function getBufferViaCurl(url, headers = {}, timeoutSec = 6) {
  const curlBin = process.platform === "win32" ? "curl.exe" : "curl";
  const args = [
    "-fsSL",
    "--max-time",
    String(timeoutSec),
    "-A",
    "Tsundoku-DevSeeder/1.0",
    ...Object.entries(headers).flatMap(([k, v]) => ["-H", `${k}: ${v}`]),
    url,
  ];
  const { stdout } = await execFileAsync(curlBin, args, {
    encoding: "buffer",
    maxBuffer: 25 * 1024 * 1024,
  });
  const ct = detectImageContentType(stdout);
  return ct ? { buf: stdout, ct } : null;
}

async function getBufferChunkedViaCurl(url, headers = {}, chunkSize = 14336) {
  const curlBin = process.platform === "win32" ? "curl.exe" : "curl";
  const baseArgs = ["-fsSL", "--max-time", "5", "-A", "Tsundoku-DevSeeder/1.0"];
  for (const [k, v] of Object.entries(headers)) baseArgs.push("-H", `${k}: ${v}`);
  const { stdout: headOut } = await execFileAsync(curlBin, ["-I", ...baseArgs, url], {
    encoding: "utf8",
    maxBuffer: 1024 * 1024,
  });
  const lenMatch = headOut.match(/content-length:\s*(\d+)/i);
  const total = lenMatch ? Number(lenMatch[1]) : 0;
  if (!total || total <= chunkSize) return null;

  const ranges = [];
  for (let start = 0; start < total; start += chunkSize) {
    ranges.push([start, Math.min(total - 1, start + chunkSize - 1)]);
  }
  const parts = new Array(ranges.length);
  for (let i = 0; i < ranges.length; i += 4) {
    await Promise.all(
      ranges.slice(i, i + 4).map(async ([s, e], offset) => {
        const { stdout } = await execFileAsync(
          curlBin,
          [...baseArgs, "-H", `Range: bytes=${s}-${e}`, url],
          { encoding: "buffer", maxBuffer: chunkSize * 2 }
        );
        parts[i + offset] = stdout;
      })
    );
  }
  const buf = Buffer.concat(parts);
  if (buf.length !== total) return null;
  const ct = detectImageContentType(buf);
  return ct ? { buf, ct } : null;
}

async function downloadBuffer(url, headers = {}) {
  if (!url) return null;
  const preferChunked = url.includes("s4.anilist.co");
  for (let attempt = 0; attempt < 2; attempt++) {
    if (preferChunked) {
      try {
        const chunked = await getBufferChunkedViaCurl(url, headers);
        if (chunked) return chunked;
      } catch {
        // fall through
      }
    }
    try {
      const viaCurl = await getBufferViaCurl(url, headers);
      if (viaCurl) return viaCurl;
    } catch {
      // fall through
    }
    if (!preferChunked) {
      try {
        const chunked = await getBufferChunkedViaCurl(url, headers);
        if (chunked) return chunked;
      } catch {
        // fall through
      }
    }
    try {
      const result = await getBufferOnce(url, headers, 4, 5000);
      if (result) return result;
    } catch {
      // retry
    }
    if (attempt === 0) {
      await new Promise((r) => setTimeout(r, 250));
    }
  }
  return null;
}

function extFromContentType(ct, fallbackUrl = "") {
  if (ct.includes("png")) return ".png";
  if (ct.includes("webp")) return ".webp";
  if (ct.includes("jpeg") || ct.includes("jpg")) return ".jpg";
  if (fallbackUrl.endsWith(".png")) return ".png";
  if (fallbackUrl.endsWith(".webp")) return ".webp";
  return ".jpg";
}

let MEDIA_DIR = path.join(dataDir, "data", "media");

async function saveLocalAsset(mediaId, relDir, baseName, url) {
  const downloaded = await downloadBuffer(url);
  if (!downloaded) return null;
  const ext = extFromContentType(downloaded.ct, url);
  const absDir = path.join(MEDIA_DIR, mediaId, relDir);
  fs.mkdirSync(absDir, { recursive: true });
  const fileName = `${baseName}${ext}`;
  fs.writeFileSync(path.join(absDir, fileName), downloaded.buf);
  const cleanRel = relDir.replace(/\\/g, "/");
  return `/media-assets/${mediaId}/${cleanRel ? cleanRel + "/" : ""}${fileName}`;
}

async function uploadCoverByBytes(mediaId, buf, filename = "cover.jpg", source = null, setAsActive = true) {
  const form = new FormData();
  form.append("file", new Blob([buf], { type: "image/jpeg" }), filename);
  if (source) form.append("source", source);
  if (setAsActive) form.append("setAsActive", "true");
  const res = await fetch(`${BASE_URL}/api/media/${mediaId}/covers`, {
    method: "POST",
    body: form,
  });
  if (!res.ok) {
    throw new Error(`Upload cover failed (${res.status}): ${await res.text()}`);
  }
  return res.json();
}

async function uploadGalleryByBytes(mediaId, buf, title, filename = "screen.jpg") {
  const form = new FormData();
  form.append("image", new Blob([buf], { type: "image/jpeg" }), filename);
  form.append("title", title);
  const res = await fetch(`${BASE_URL}/api/media/${mediaId}/gallery`, {
    method: "POST",
    body: form,
  });
  if (!res.ok) {
    throw new Error(`Upload gallery failed (${res.status}): ${await res.text()}`);
  }
  return res.json();
}

// ---------------------------------------------------------------------------
// External metadata fetchers (AniList, Jikan, iTunes, Steam, OpenLibrary)
// ---------------------------------------------------------------------------

async function fetchAniListMedia(ids) {
  const query = `
    query ($ids: [Int]) {
      Page(perPage: 25) {
        media(id_in: $ids) {
          id
          type
          title { romaji native english }
          coverImage { extraLarge large }
          bannerImage
          averageScore
          episodes
          chapters
          volumes
          startDate { year month day }
          trailer { id site }
          description(asHtml: false)
        }
      }
    }
  `;
  try {
    const res = await fetch("https://graphql.anilist.co", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ query, variables: { ids } }),
      signal: AbortSignal.timeout(15000),
    });
    if (!res.ok) return new Map();
    const json = await res.json();
    const map = new Map();
    for (const m of json?.data?.Page?.media ?? []) {
      map.set(m.id, m);
    }
    return map;
  } catch {
    return new Map();
  }
}

async function fetchNoragamiAniListRich() {
  const query = `
    query {
      Media(id: 20447, type: ANIME) {
        id
        idMal
        title { romaji native english }
        coverImage { extraLarge large }
        bannerImage
        averageScore
        trailer { id site }
        characters(sort: [ROLE, RELEVANCE], perPage: 10) {
          edges {
            role
            node { name { full } image { large } }
            voiceActors(language: JAPANESE) { name { full } image { large } }
          }
        }
        staff(sort: [RELEVANCE], perPage: 8) {
          edges {
            role
            node { name { full } image { large } }
          }
        }
        recommendations(perPage: 6, sort: RATING_DESC) {
          nodes {
            mediaRecommendation {
              id
              title { romaji english }
              coverImage { large }
              averageScore
            }
          }
        }
        relations {
          edges {
            relationType
            node {
              id
              type
              format
              episodes
              chapters
              volumes
              averageScore
              startDate { year }
              title { romaji english native }
              coverImage { large }
            }
          }
        }
      }
    }
  `;
  const res = await fetch("https://graphql.anilist.co", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ query }),
    signal: AbortSignal.timeout(20000),
  });
  if (!res.ok) throw new Error(`AniList Noragami fetch failed: ${res.status}`);
  const json = await res.json();
  return json.data.Media;
}

async function fetchJikanPictures(malId) {
  try {
    const res = await fetch(`https://api.jikan.moe/v4/anime/${malId}/pictures`, {
      signal: AbortSignal.timeout(12000),
    });
    if (!res.ok) return [];
    const j = await res.json();
    return (j.data || [])
      .map((p) => p?.jpg?.large_image_url || p?.jpg?.image_url)
      .filter(Boolean);
  } catch {
    return [];
  }
}

async function fetchJikanEpisodes(malId) {
  try {
    const res = await fetch(`https://api.jikan.moe/v4/anime/${malId}/episodes`, {
      signal: AbortSignal.timeout(12000),
    });
    if (!res.ok) return [];
    const j = await res.json();
    return j.data || [];
  } catch {
    return [];
  }
}

async function fetchImdbPoster(term) {
  try {
    const clean = term.toLowerCase().replace(/[^a-z0-9 ]/g, "").trim();
    const slug = encodeURIComponent(clean);
    const url = `https://v3.sg.media-imdb.com/suggestion/${slug[0]}/${slug}.json`;
    const res = await fetch(url, { signal: AbortSignal.timeout(12000) });
    if (!res.ok) return null;
    const j = await res.json();
    const hit = (j.d || []).find((x) => x.i?.imageUrl);
    return hit?.i?.imageUrl || null;
  } catch {
    return null;
  }
}

async function fetchItunesPoster(term, mediaType) {
  try {
    const url = `https://itunes.apple.com/search?term=${encodeURIComponent(term)}&media=${mediaType}&limit=3`;
    const res = await fetch(url, { signal: AbortSignal.timeout(12000) });
    if (res.ok) {
      const j = await res.json();
      const hit = (j.results || []).find((r) => r.artworkUrl100);
      if (hit) {
        return hit.artworkUrl100.replace("100x100bb", "600x900bb");
      }
    }
  } catch {
    // fallback below
  }
  return fetchImdbPoster(term);
}

async function fetchSteamAchievements(appId) {
  // Fetch public Steam global achievement percentages + store header/capsule if available
  // Store API gives reliable game metadata; achievements fallback gracefully if Steam key isn't present.
  try {
    const res = await fetch(`https://store.steampowered.com/api/appdetails?appids=${appId}&l=russian`, {
      signal: AbortSignal.timeout(12000),
    });
    if (!res.ok) return null;
    const j = await res.json();
    return j?.[String(appId)]?.data || null;
  } catch {
    return null;
  }
}

// ---------------------------------------------------------------------------
// Local DB discovery & reuse
// ---------------------------------------------------------------------------

function findExistingUserDb() {
  const candidates = [];
  if (process.env.LOCALAPPDATA) {
    candidates.push(path.join(process.env.LOCALAPPDATA, "Tsundoku", "data", "tracker.db"));
    candidates.push(path.join(process.env.LOCALAPPDATA, "Tsundoku", "tracker.db"));
  }
  if (process.env.HOME) {
    candidates.push(path.join(process.env.HOME, ".local", "share", "Tsundoku", "tracker.db"));
  }
  candidates.push(path.join(ROOT, "dist", "Tsundoku-Portable", "data", "tracker.db"));

  for (const cand of candidates) {
    if (path.resolve(cand) === path.resolve(DB_PATH)) continue;
    if (!fs.existsSync(cand)) continue;
    try {
      const db = new DatabaseSync(cand, { readOnly: true });
      const row = db.prepare("SELECT COUNT(*) AS cnt FROM MediaItems").get();
      db.close();
      if (row && row.cnt > 0) {
        return cand;
      }
    } catch {
      // ignore invalid db
    }
  }
  return null;
}

function importUserDbItems(sourceDbPath, targetDataDir) {
  console.log(`📦 Found existing local DB with items: ${sourceDbPath}`);
  const srcDb = new DatabaseSync(sourceDbPath, { readOnly: true });
  const srcMediaDir = path.join(path.dirname(sourceDbPath), "media");
  const srcCoversDir = path.join(path.dirname(sourceDbPath), "covers");
  const dstDb = new DatabaseSync(DB_PATH);

  const items = srcDb.prepare("SELECT * FROM MediaItems LIMIT 20").all();
  let copied = 0;
  for (const item of items) {
    const exists = dstDb.prepare("SELECT 1 FROM MediaItems WHERE Lower(Title) = Lower(?)").get(item.Title);
    if (exists) continue;
    const cols = Object.keys(item);
    const placeholders = cols.map(() => "?").join(",");
    const values = cols.map((c) => item[c]);
    dstDb.prepare(`INSERT OR IGNORE INTO MediaItems (${cols.map((c) => `"${c}"`).join(",")}) VALUES (${placeholders})`).run(...values);

    const mediaSub = path.join(srcMediaDir, item.Id);
    if (fs.existsSync(mediaSub)) {
      fs.cpSync(mediaSub, path.join(targetDataDir, "media", item.Id), { recursive: true });
    }
    if (item.CoverUrl && item.CoverUrl.startsWith("/covers/")) {
      const coverFile = path.join(srcCoversDir, path.basename(item.CoverUrl));
      if (fs.existsSync(coverFile)) {
        fs.mkdirSync(path.join(targetDataDir, "covers"), { recursive: true });
        fs.copyFileSync(coverFile, path.join(targetDataDir, "covers", path.basename(item.CoverUrl)));
      }
    }
    copied++;
  }
  srcDb.close();
  dstDb.close();
  console.log(`  ✓ Imported ${copied} existing titles from local DB`);
}

// ---------------------------------------------------------------------------
// Main seeding flow
// ---------------------------------------------------------------------------

async function main() {
  console.log(`🌱 Seeding Tsundoku Dev-DB in: ${dataDir}`);
  if (!keep && fs.existsSync(dataDir)) {
    fs.rmSync(dataDir, { recursive: true, force: true });
  }
  fs.mkdirSync(dataDir, { recursive: true });

  const existingUserDb = findExistingUserDb();

  // 1. Start headless server once to initialize clean SQLite schema & handle image conversions
  const srvCmd = resolveServerCommand();
  console.log(`🚀 Starting temporary backend (${srvCmd.cmd}) on ${BASE_URL}...`);
  const srv = spawn(
    srvCmd.cmd,
    [...srvCmd.args, "--headless", "--data-dir", dataDir, "--port", String(port)],
    { cwd: ROOT, stdio: ["ignore", "pipe", "pipe"] }
  );
  srv.stderr.on("data", (d) => {
    const s = d.toString().trim();
    if (s && s.includes("ERROR")) console.error("  [server]", s);
  });

  try {
    await waitForServer(BASE_URL);
    console.log("  ✓ Backend schema initialized and ready.");

    if (existingUserDb) {
      await stopServer(srv);
      importUserDbItems(existingUserDb, dataDir);
      // Restart server
      const srv2 = spawn(
        srvCmd.cmd,
        [...srvCmd.args, "--headless", "--data-dir", dataDir, "--port", String(port)],
        { cwd: ROOT, stdio: ["ignore", "pipe", "pipe"] }
      );
      await waitForServer(BASE_URL);
      return await seedWithRunningServer(srv2);
    }

    await seedWithRunningServer(srv);
  } catch (err) {
    await stopServer(srv);
    throw err;
  }
}

async function seedWithRunningServer(srv) {
  const now = new Date();
  const curYear = now.getUTCFullYear();
  const curMonth = now.getUTCMonth();

  try {
    const storageInfo = await apiJson("/api/settings/storage").catch(() => null);
    if (storageInfo?.paths?.mediaDirectory) {
      MEDIA_DIR = storageInfo.paths.mediaDirectory;
    }
    console.log(`📁 Media assets directory: ${MEDIA_DIR}`);

    // -----------------------------------------------------------------------
    // 1. Fetch live metadata from AniList / Jikan / iTunes / Steam
    // -----------------------------------------------------------------------
    console.log("🌐 Fetching live metadata & covers from AniList / Jikan / OpenLibrary / Steam / iTunes...");
    const [
      noragamiAL,
      jikanPics,
      jikanAragotoPics,
      jikanEps,
      aniListExtra,
      bbPoster,
      sevPoster,
      tlouPoster,
      interstellarPoster,
      inceptionPoster,
      matrixPoster,
      bg3Steam,
    ] = await Promise.all([
      fetchNoragamiAniListRich(),
      fetchJikanPictures(20507),
      fetchJikanPictures(30503),
      fetchJikanEpisodes(20507),
      fetchAniListMedia([
        21128, // Noragami Aragoto
        154587, // Sousou no Frieren
        5114, // Fullmetal Alchemist: Brotherhood (bones)
        21519, // Kimi no Na wa.
        101922, // Kimetsu no Yaiba
        9253, // Steins;Gate
        59692, // Noragami Manga (check via search fallback if needed)
        30002, // Berserk Manga
        105778, // Chainsaw Man Manga
        85611, // Tokyo Ghoul Manga
      ]),
      fetchItunesPoster("Breaking Bad", "tvShow"),
      fetchImdbPoster("Severance"),
      fetchItunesPoster("The Last of Us", "tvShow"),
      fetchItunesPoster("Interstellar", "movie"),
      fetchItunesPoster("Inception", "movie"),
      fetchImdbPoster("Matrix Reloaded"),
      fetchSteamAchievements(1086940),
    ]);

    // Also resolve Noragami Manga cover via AniList search if ID 59692 wasn't exact
    let noragamiMangaAL = aniListExtra.get(59692);
    if (!noragamiMangaAL) {
      const mRes = await fetch("https://graphql.anilist.co", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          query: `{ Media(search: "Noragami", type: MANGA) { id title { romaji native } coverImage { extraLarge large } averageScore chapters volumes } }`,
        }),
      }).then((r) => r.json()).catch(() => null);
      noragamiMangaAL = mRes?.data?.Media || null;
    }

    // -----------------------------------------------------------------------
    // 2. Create Franchise for Noragami
    // -----------------------------------------------------------------------
    const franchiseId = upperUuid();

    // -----------------------------------------------------------------------
    // 3. Create Reference Anime: Noragami (Бездомный бог)
    // -----------------------------------------------------------------------
    const noragamiEpisodes = [];
    const fallbackEpTitles = [
      "A Housecat, a Stray God, and a Tail",
      "Snow-like",
      "Bidden Calamity",
      "Where Happiness Lies",
      "Borderline",
      "Scary Person",
      "Uncertainty & Destiny",
      "Over the Line",
      "Name",
      "Regarded with Hate",
      "Abandoned God",
      "A Scrap of a Memory",
    ];
    for (let i = 1; i <= 12; i++) {
      const ep = jikanEps.find((e) => e.mal_id === i);
      // Historical Winter 2014 weekly Sunday air dates (2014-01-05 .. 2014-03-23)
      const epAirDate = new Date(Date.UTC(2014, 0, 5 + (i - 1) * 7))
        .toISOString()
        .slice(0, 10);
      noragamiEpisodes.push({
        number: i,
        title: ep?.title || fallbackEpTitles[i - 1],
        airDate: epAirDate,
      });
    }

    const noragami = await apiJson("/api/media", "POST", {
      type: "tvshow",
      isAnime: true,
      title: "Бездомный бог",
      romajiTitle: "Noragami",
      altTitles: ["Noragami", "Бездомный бог", "ノラガミ", "Stray God"],
      status: 1, // InProgress
      score: 9,
      studio: "bones",
      director: "Котаро Тамура",
      watchedOn: "AnimeLib",
      releaseYear: 2014,
      releaseDate: "2014-01-05T00:00:00Z",
      endDate: "2014-03-23T00:00:00Z",
      releaseStatus: "FINISHED",
      episodeDurationMinutes: 24,
      genres: "Боевик, Приключения, Комедия, Сверхъестественное",
      tags: "Боги, Ёкаи, Синки, Сёнэн, Токио, Клинки",
      description:
        "Ято — безымянный бог без собственного храма, мечтающий однажды стать самым почитаемым божеством Японии. Чтобы накопить на святилище, он берётся за любые поручения всего за 5 иен. Случайная встреча со школьницей Хиёри Ики и непокорным духом Юкинэ навсегда меняет его судьбу.",
      trailerVideoId: noragamiAL?.trailer?.id || "IQ3bQ3-d3kY",
      externalRating: 7.9,
      externalRatingVotes: 248310,
      externalRatingsJson: JSON.stringify([
        { source: "AniList", score: 7.9, votes: 248310 },
        { source: "Shikimori", score: 8.0, votes: 145200 },
        { source: "AnimeLib", score: 8.5, votes: 42800 },
        { source: "Kitsu", score: 8.1, votes: 91400 },
      ]),
      franchiseOrder: 1,
      seasons: [
        {
          seasonNumber: 1,
          title: "Сезон 1",
          totalEpisodes: 12,
          currentEpisode: 2,
          status: 1,
          airDate: "2014-01-05T00:00:00Z",
          episodesData: JSON.stringify(noragamiEpisodes),
        },
      ],
    });
    console.log(`  ✓ Created Noragami (${noragami.id})`);

    // Covers for Noragami: Main cover + 2+ alt covers!
    const coverUrls = [
      noragamiAL?.coverImage?.extraLarge || noragamiAL?.coverImage?.large,
      ...jikanPics.slice(0, 4),
      aniListExtra.get(21128)?.coverImage?.extraLarge,
      noragamiMangaAL?.coverImage?.extraLarge,
    ].filter(Boolean);

    const uniqueCovers = [...new Set(coverUrls)];
    let uploadedCovers = 0;
    for (let i = 0; i < uniqueCovers.length && uploadedCovers < 3; i++) {
      const dl = await downloadBuffer(uniqueCovers[i]);
      if (!dl) continue;
      // First uploaded becomes active, or set first as active after all
      await uploadCoverByBytes(
        noragami.id,
        dl.buf,
        `noragami_cover_${i}.jpg`,
        i === 0 ? "AniList" : i === 1 ? "Shikimori" : "AnimeLib",
        i === 0
      );
      uploadedCovers++;
    }
    const refreshedNoragami = await apiJson(`/api/media/${noragami.id}`).catch(() => null);
    if (refreshedNoragami?.coverUrl) {
      noragami.coverUrl = refreshedNoragami.coverUrl;
    }
    console.log(`  ✓ Uploaded ${uploadedCovers} covers for Noragami`);

    // Gallery screenshots for Noragami (4 screenshots)
    const galleryCandidates = [
      noragamiAL?.bannerImage,
      ...jikanPics,
      ...jikanAragotoPics,
      aniListExtra.get(21128)?.bannerImage,
      noragamiAL?.coverImage?.extraLarge,
      aniListExtra.get(21128)?.coverImage?.extraLarge,
      noragamiMangaAL?.coverImage?.extraLarge,
      noragamiAL?.coverImage?.large,
    ].filter(Boolean);
    const uniqueGallery = [...new Set(galleryCandidates)];
    const galleryTitles = [
      "Ято и Хиёри на крыше",
      "Синки Сэкки в действии",
      "Ночной Токио и скверна",
      "Святилище пяти иен",
    ];
    let uploadedGallery = 0;
    for (let i = 0; i < uniqueGallery.length && uploadedGallery < 4; i++) {
      const dl = await downloadBuffer(uniqueGallery[i]);
      if (!dl) continue;
      await uploadGalleryByBytes(
        noragami.id,
        dl.buf,
        galleryTitles[uploadedGallery] || `Скриншот ${uploadedGallery + 1}`,
        `noragami_gal_${uploadedGallery}.jpg`
      );
      uploadedGallery++;
    }
    console.log(`  ✓ Uploaded ${uploadedGallery} gallery screenshots for Noragami`);

    // Download Cast (characters + seiyuu), Staff, Creator, Recommendations, Related locally into media/{noragami.id}/
    const castList = [];
    for (let i = 0; i < (noragamiAL?.characters?.edges || []).length; i++) {
      const edge = noragamiAL.characters.edges[i];
      const charName = edge.node?.name?.full;
      if (!charName) continue;
      const va = edge.voiceActors?.[0];
      const charImg = await saveLocalAsset(noragami.id, "cast", `char_${i}`, edge.node?.image?.large);
      const vaImg = va?.image?.large
        ? await saveLocalAsset(noragami.id, "cast", `va_${i}`, va.image.large)
        : null;
      castList.push({
        name: va?.name?.full || charName,
        character: charName,
        photoUrl: charImg,
        characterRole: edge.role || (i < 3 ? "MAIN" : "SUPPORTING"),
        characterImageUrl: charImg,
        voiceActorName: va?.name?.full || null,
        voiceActorImageUrl: vaImg,
      });
    }

    const staffList = [];
    for (let i = 0; i < (noragamiAL?.staff?.edges || []).length; i++) {
      const edge = noragamiAL.staff.edges[i];
      const staffName = edge.node?.name?.full;
      if (!staffName) continue;
      const imgUrl = await saveLocalAsset(noragami.id, "staff", `staff_${i}`, edge.node?.image?.large);
      staffList.push({
        name: staffName,
        role: edge.role || "Creator",
        imageUrl: imgUrl,
      });
    }
    // Ensure Adachitoka & Koutarou Tamura are in staffList
    if (!staffList.some((s) => s.name.toLowerCase().includes("adachitoka"))) {
      staffList.unshift({
        name: "Adachitoka",
        role: "Original Creator",
        imageUrl: staffList[0]?.imageUrl || null,
      });
    }
    if (!staffList.some((s) => s.name.toLowerCase().includes("tamura"))) {
      staffList.splice(1, 0, {
        name: "Koutarou Tamura",
        role: "Director",
        imageUrl: staffList[0]?.imageUrl || null,
      });
    }
    const creatorImageUrl = staffList.find((s) => s.imageUrl)?.imageUrl || null;

    // Recommendations (6 items with local covers)
    const recList = [];
    const recNodes = noragamiAL?.recommendations?.nodes || [];
    for (let i = 0; i < recNodes.length; i++) {
      const r = recNodes[i]?.mediaRecommendation;
      if (!r) continue;
      const localCover = await saveLocalAsset(noragami.id, "recs", `rec_${i}`, r.coverImage?.large);
      recList.push({
        id: String(r.id),
        title: r.title?.english || r.title?.romaji || `Рекомендация ${i + 1}`,
        coverUrl: localCover,
        rating: r.averageScore ? Number((r.averageScore / 10).toFixed(1)) : 8.0,
        source: "AniList",
      });
    }

    // Related items (Noragami Aragoto, OVA, Manga, etc. with local covers)
    const relatedList = [];
    const relEdges = noragamiAL?.relations?.edges || [];
    for (let i = 0; i < relEdges.length; i++) {
      const edge = relEdges[i];
      const node = edge?.node;
      if (!node) continue;
      const localCover = await saveLocalAsset(noragami.id, "related", `rel_${i}`, node.coverImage?.large);
      relatedList.push({
        id: String(node.id),
        title: node.title?.english || node.title?.romaji || "Related",
        originalTitle: node.title?.native || null,
        romajiTitle: node.title?.romaji || null,
        coverUrl: localCover,
        type: node.type === "MANGA" ? "manga" : node.format === "MOVIE" ? "movie" : "tvshow",
        format: node.format || null,
        year: node.startDate?.year || null,
        rawRelationType: edge.relationType || "SEQUEL",
        score: node.averageScore ? Number((node.averageScore / 10).toFixed(1)) : null,
        episodes: node.episodes || null,
        chapters: node.chapters || null,
        volumes: node.volumes || null,
        externalSource: "AniList",
      });
    }

    // -----------------------------------------------------------------------
    // 4. Create Rich Library Titles Across ALL Categories & Statuses
    // -----------------------------------------------------------------------
    const mediaSpecs = [
      // Anime (franchise part 2 -> Planned with release date in current month for Calendar Backlog Deadline!)
      {
        key: "noragami2",
        payload: {
          type: "tvshow",
          isAnime: true,
          title: "Бездомный бог: Арагото",
          romajiTitle: "Noragami Aragoto",
          altTitles: ["Noragami Aragoto", "Бездомный бог 2", "ノラガミ ARAGOTO"],
          status: 0, // Planned
          studio: "bones",
          director: "Котаро Тамура",
          releaseYear: 2015,
          releaseDate: addDays(now, 9).toISOString(),
          episodeDurationMinutes: 24,
          genres: "Боевик, Приключения, Сверхъестественное",
          tags: "Бисямонтэн, Эбису, Сиквел, Сёнэн",
          description: "Второй сезон истории о боге без храма: прошлое Бисямонтэн и заговор на небесах Такамагахары.",
          externalId: "21128",
          externalSource: "anilist",
          externalRating: 8.1,
          franchiseOrder: 2,
          seasons: [{ seasonNumber: 1, title: "Сезон 2", totalEpisodes: 13, currentEpisode: 0, status: 0 }],
        },
        coverUrl: aniListExtra.get(21128)?.coverImage?.extraLarge,
      },
      {
        key: "frieren",
        payload: {
          type: "tvshow",
          isAnime: true,
          title: "Провожающая в последний путь Фрирен",
          romajiTitle: "Sousou no Frieren",
          altTitles: ["Frieren: Beyond Journey's End", "葬送のフリーレン"],
          status: 1, // InProgress
          score: 10,
          studio: "Madhouse",
          director: "Кэйитиро Сайто",
          watchedOn: "AniList",
          releaseYear: 2023,
          releaseDate: "2023-09-29T00:00:00Z",
          releaseStatus: "RELEASING",
          episodeDurationMinutes: 24,
          genres: "Приключения, Драма, Фэнтези",
          tags: "Эльфы, Магия, Дорога, Меланхолия",
          description: "Эльфийка Фрирен отправляется в новое путешествие к краю земли, чтобы переосмыслить годы, проведённые с отрядом героев.",
          externalId: "154587",
          externalSource: "anilist",
          externalRating: 9.1,
          seasons: [
            {
              seasonNumber: 1,
              title: "Сезон 1",
              totalEpisodes: 28,
              currentEpisode: 18,
              status: 1,
              episodesData: JSON.stringify(
                Array.from({ length: 28 }, (_, idx) => {
                  let airDate;
                  if (idx === 18) {
                    airDate = addDays(now, -4).toISOString().slice(0, 10);
                  } else if (idx === 19) {
                    airDate = addDays(now, 3).toISOString().slice(0, 10);
                  } else {
                    airDate = `2023-10-${String((idx % 28) + 1).padStart(2, "0")}`;
                  }
                  return {
                    number: idx + 1,
                    title: `Эпизод ${idx + 1}`,
                    airDate,
                  };
                })
              ),
            },
          ],
        },
        coverUrl: aniListExtra.get(154587)?.coverImage?.extraLarge,
      },
      {
        key: "fmab",
        payload: {
          type: "tvshow",
          isAnime: true,
          title: "Стальной алхимик: Братство",
          romajiTitle: "Fullmetal Alchemist: Brotherhood",
          status: 2, // Completed
          score: 10,
          studio: "bones",
          releaseYear: 2009,
          releaseDate: "2009-04-05T00:00:00Z",
          episodeDurationMinutes: 24,
          genres: "Боевик, Приключения, Драма, Фэнтези",
          tags: "Алхимия, Братья, Философский камень",
          description: "Братья Элрики ищут Философский камень, чтобы вернуть утраченные тела.",
          externalId: "5114",
          externalSource: "anilist",
          externalRating: 9.0,
          seasons: [{ seasonNumber: 1, title: "Сезон 1", totalEpisodes: 64, currentEpisode: 64, status: 2 }],
        },
        coverUrl: aniListExtra.get(5114)?.coverImage?.extraLarge,
        finishedMonthsAgo: 1,
      },
      {
        key: "yourname",
        payload: {
          type: "movie",
          isAnime: true,
          title: "Твоё имя",
          romajiTitle: "Kimi no Na wa.",
          status: 2, // Completed
          score: 9,
          studio: "CoMix Wave Films",
          director: "Макото Синкай",
          durationMinutes: 106,
          releaseYear: 2016,
          releaseDate: "2016-08-26T00:00:00Z",
          genres: "Драма, Романтика, Сверхъестественное",
          tags: "Комета, Обмен телами, Токио",
          description: "История юноши из Токио и девушки из провинции, которые внезапно меняются телами во сне.",
          externalId: "21519",
          externalSource: "anilist",
          externalRating: 8.6,
        },
        coverUrl: aniListExtra.get(21519)?.coverImage?.extraLarge,
        finishedMonthsAgo: 2,
      },
      {
        key: "kimetsu",
        payload: {
          type: "tvshow",
          isAnime: true,
          title: "Клинок, рассекающий демонов",
          romajiTitle: "Kimetsu no Yaiba",
          status: 4, // Dropped
          score: 6,
          studio: "ufotable",
          releaseYear: 2019,
          releaseDate: "2019-04-06T00:00:00Z",
          episodeDurationMinutes: 24,
          genres: "Боевик, Фэнтези",
          tags: "Демоны, Катана, Сёнэн",
          description: "Тандзиро вступает в корпус истребителей демонов ради спасения сестры.",
          externalId: "101922",
          externalSource: "anilist",
          externalRating: 8.4,
          seasons: [{ seasonNumber: 1, title: "Сезон 1", totalEpisodes: 26, currentEpisode: 11, status: 4 }],
        },
        coverUrl: aniListExtra.get(101922)?.coverImage?.extraLarge,
        dropReason: "fillers",
        dropNotes: "Слишком предсказуемая формула арок и затянутые объяснения приёмов.",
      },

      // TV Shows (non-anime)
      {
        key: "breakingbad",
        payload: {
          type: "tvshow",
          isAnime: false,
          title: "Во все тяжкие",
          romajiTitle: "Breaking Bad",
          status: 2, // Completed
          score: 10,
          director: "Винс Гиллиган",
          network: "AMC",
          releaseYear: 2008,
          releaseDate: "2008-01-20T00:00:00Z",
          episodeDurationMinutes: 47,
          genres: "Криминал, Драма, Триллер",
          tags: "Альбукерке, Хайзенберг, Химия",
          description: "Учитель химии Уолтер Уайт превращается в безжалостного наркобарона.",
          externalId: "1396",
          externalSource: "tmdb",
          externalRating: 9.5,
          seasons: [
            { seasonNumber: 1, title: "Сезон 1", totalEpisodes: 7, currentEpisode: 7, status: 2 },
            { seasonNumber: 2, title: "Сезон 2", totalEpisodes: 13, currentEpisode: 13, status: 2 },
            { seasonNumber: 3, title: "Сезон 3", totalEpisodes: 13, currentEpisode: 13, status: 2 },
          ],
        },
        coverUrl: bbPoster,
        finishedMonthsAgo: 3,
      },
      {
        key: "severance",
        payload: {
          type: "tvshow",
          isAnime: false,
          title: "Разделение",
          romajiTitle: "Severance",
          status: 1, // InProgress
          score: 9,
          director: "Бен Стиллер",
          network: "Apple TV+",
          releaseYear: 2022,
          releaseDate: "2022-02-18T00:00:00Z",
          releaseStatus: "RELEASING",
          episodeDurationMinutes: 50,
          genres: "Научная фантастика, Триллер, Драма",
          tags: "Офис, Память, Антиутопия, Тайна",
          description: "Сотрудники корпорации Lumon проходят процедуру разделения рабочих и личных воспоминаний.",
          externalId: "95396",
          externalSource: "tmdb",
          externalRating: 8.7,
          seasons: [
            { seasonNumber: 1, title: "Сезон 1", totalEpisodes: 9, currentEpisode: 9, status: 2 },
            {
              seasonNumber: 2,
              title: "Сезон 2",
              totalEpisodes: 10,
              currentEpisode: 4,
              status: 1,
              episodesData: JSON.stringify(
                Array.from({ length: 10 }, (_, idx) => {
                  let airDate;
                  if (idx === 4) {
                    airDate = addDays(now, -2).toISOString().slice(0, 10);
                  } else if (idx === 5) {
                    airDate = addDays(now, 5).toISOString().slice(0, 10);
                  } else {
                    airDate = `2025-02-${String(idx + 10).padStart(2, "0")}`;
                  }
                  return {
                    number: idx + 1,
                    title: `Глава ${idx + 1}`,
                    airDate,
                  };
                })
              ),
            },
          ],
        },
        coverUrl: sevPoster,
      },
      {
        key: "tlou",
        payload: {
          type: "tvshow",
          isAnime: false,
          title: "Одни из нас",
          romajiTitle: "The Last of Us",
          status: 3, // OnHold
          score: 8,
          network: "HBO",
          releaseYear: 2023,
          releaseDate: "2023-01-15T00:00:00Z",
          episodeDurationMinutes: 55,
          genres: "Драма, Постапокалипсис, Боевик",
          tags: "Выживание, Элли, Джоэл",
          description: "Контрабандист Джоэл сопровождает девочку Элли через разрушенные США.",
          externalId: "100088",
          externalSource: "tmdb",
          externalRating: 8.8,
          seasons: [{ seasonNumber: 1, title: "Сезон 1", totalEpisodes: 9, currentEpisode: 5, status: 3 }],
        },
        coverUrl: tlouPoster,
      },

      // Movies
      {
        key: "interstellar",
        payload: {
          type: "movie",
          isAnime: false,
          title: "Интерстеллар",
          romajiTitle: "Interstellar",
          status: 2, // Completed
          score: 10,
          director: "Кристофер Нолан",
          studio: "Syncopy",
          durationMinutes: 169,
          releaseYear: 2014,
          releaseDate: "2014-11-07T00:00:00Z",
          genres: "Научная фантастика, Драма, Приключения",
          tags: "Космос, Гравитация, Чёрная дыра, Время",
          description: "Экспедиция сквозь червоточину в поисках нового дома для человечества.",
          externalId: "157336",
          externalSource: "tmdb",
          externalRating: 8.7,
        },
        coverUrl: interstellarPoster,
        finishedMonthsAgo: 1,
      },
      {
        key: "inception",
        payload: {
          type: "movie",
          isAnime: false,
          title: "Начало",
          romajiTitle: "Inception",
          status: 2, // Completed
          score: 9,
          director: "Кристофер Нолан",
          studio: "Warner Bros.",
          durationMinutes: 148,
          releaseYear: 2010,
          releaseDate: "2010-07-16T00:00:00Z",
          genres: "Научная фантастика, Боевик, Триллер",
          tags: "Сны, Подсознание, Ограбление",
          description: "Кобб и его команда проникают в сны, чтобы внедрить идею в подсознание цели.",
          externalId: "27205",
          externalSource: "tmdb",
          externalRating: 8.4,
        },
        coverUrl: inceptionPoster,
        finishedMonthsAgo: 4,
      },
      {
        key: "matrix",
        payload: {
          type: "movie",
          isAnime: false,
          title: "Матрица: Перезагрузка",
          romajiTitle: "The Matrix Reloaded",
          status: 4, // Dropped
          score: 5,
          director: "Сёстры Вачовски",
          studio: "Village Roadshow",
          durationMinutes: 138,
          releaseYear: 2003,
          releaseDate: "2003-05-15T00:00:00Z",
          genres: "Научная фантастика, Боевик",
          tags: "Киберпанк, Виртуальная реальность",
          description: "Нео узнаёт больше об архитектуре Матрицы и грядущей атаке машин на Зион.",
          externalId: "604",
          externalSource: "tmdb",
          externalRating: 7.2,
        },
        coverUrl: matrixPoster,
        dropReason: "no_time",
        dropNotes: "Перегруженная философия в середине пересмотра.",
      },

      // Manga
      {
        key: "noragami_manga",
        payload: {
          type: "manga",
          title: "Бездомный бог (Манга)",
          romajiTitle: "Noragami",
          author: "Adachitoka",
          status: 1, // InProgress
          score: 9,
          totalChapters: 109,
          currentChapter: 45,
          totalVolumes: 27,
          currentVolume: 12,
          releaseYear: 2010,
          releaseDate: "2010-12-06T00:00:00Z",
          genres: "Боевик, Драма, Сверхъестественное, Сёнэн",
          tags: "Боги, Ёкаи, Оригинал",
          description: "Оригинальная манга Адатитоки о скитаниях бога Ято, Хиёри и Юкинэ.",
          externalId: String(noragamiMangaAL?.id || 59692),
          externalSource: "anilist",
          externalRating: 8.3,
          franchiseOrder: 3,
        },
        coverUrl: noragamiMangaAL?.coverImage?.extraLarge || noragamiAL?.coverImage?.extraLarge,
      },
      {
        key: "berserk",
        payload: {
          type: "manga",
          title: "Берсерк",
          romajiTitle: "Berserk",
          author: "Кэнтаро Миура",
          status: 2, // Completed
          score: 10,
          totalChapters: 364,
          currentChapter: 364,
          totalVolumes: 41,
          currentVolume: 41,
          releaseYear: 1989,
          releaseDate: "1989-08-25T00:00:00Z",
          genres: "Тёмное фэнтези, Сэйнэн, Боевик, Драма",
          tags: "Гатс, Мечи, Средневековье, Демоны",
          description: "Эпическая сага о Чёрном Мечнике Гатсе и его борьбе против судьбы.",
          externalId: "30002",
          externalSource: "anilist",
          externalRating: 9.4,
        },
        coverUrl: aniListExtra.get(30002)?.coverImage?.extraLarge,
        finishedMonthsAgo: 2,
      },
      {
        key: "chainsaw",
        payload: {
          type: "manga",
          title: "Человек-бензопила",
          romajiTitle: "Chainsaw Man",
          author: "Тацуки Фудзимото",
          status: 3, // OnHold
          score: 8,
          totalChapters: 180,
          currentChapter: 97,
          totalVolumes: 18,
          currentVolume: 11,
          releaseYear: 2018,
          releaseDate: "2018-12-03T00:00:00Z",
          genres: "Боевик, Ужасы, Сёнэн",
          tags: "Демоны, Безумие, Охотники",
          description: "Дэндзи заключает контракт с демоном Потитой и становится охотником на демонов.",
          externalId: "105778",
          externalSource: "anilist",
          externalRating: 8.7,
        },
        coverUrl: aniListExtra.get(105778)?.coverImage?.extraLarge,
      },

      // Games (with Steam achievements!)
      {
        key: "bg3",
        payload: {
          type: "game",
          title: "Baldur's Gate 3",
          status: 1, // InProgress
          platform: "PC",
          userPlatform: "Steam",
          hoursPlayed: 125,
          score: 10,
          studio: "Larian Studios",
          releaseYear: 2023,
          releaseDate: "2023-08-03T00:00:00Z",
          genres: "RPG, Тактика, Фэнтези",
          tags: "D&D, Пошаговая, Свобода выбора, Кооператив",
          description: bg3Steam?.short_description || "Партийная ролевая игра во вселенной Dungeons & Dragons от Larian Studios.",
          externalId: "1086940",
          externalSource: "steam",
          externalRating: 9.6,
          unlockedAchievements: JSON.stringify(["Descent from Avernus", "Roleplayer", "Plot Twist"]),
        },
        coverUrl: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1086940/library_600x900_2x.jpg",
        achievements: {
          total: 54,
          items: [
            { name: "Descent from Avernus", description: "Take control of the nautiloid and escape the Hells.", iconUrl: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1086940/header.jpg" },
            { name: "Roleplayer", description: "Complete ten inspiration goals in a single playthrough.", iconUrl: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1086940/header.jpg" },
            { name: "Plot Twist", description: "Pull off a surprising betrayal.", iconUrl: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1086940/header.jpg" },
            { name: "Critical Hit", description: "Finish the game in Tactician mode.", iconUrl: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1086940/header.jpg" },
          ],
        },
      },
      {
        key: "cp2077",
        payload: {
          type: "game",
          title: "Cyberpunk 2077",
          status: 2, // Completed
          platform: "PC",
          userPlatform: "Steam",
          hoursPlayed: 85,
          score: 9,
          studio: "CD PROJEKT RED",
          releaseYear: 2020,
          releaseDate: "2020-12-10T00:00:00Z",
          genres: "Action-RPG, Открытый мир, Киберпанк",
          tags: "Найт-Сити, Импланты, Сюжет",
          description: "Приключенческая ролевая игра в мегаполисе Найт-Сити.",
          externalId: "1091500",
          externalSource: "steam",
          externalRating: 8.6,
          unlockedAchievements: JSON.stringify(["The Fool", "The Star", "Breathtaking"]),
        },
        coverUrl: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1091500/library_600x900_2x.jpg",
        finishedMonthsAgo: 2,
        achievements: {
          total: 57,
          items: [
            { name: "The Fool", description: "Become a mercenary.", iconUrl: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1091500/header.jpg" },
            { name: "The Star", description: "Leave Night City with the Aldecaldos.", iconUrl: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1091500/header.jpg" },
            { name: "Breathtaking", description: "Collect all items that once belonged to Johnny Silverhand.", iconUrl: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1091500/header.jpg" },
          ],
        },
      },
      {
        key: "hollow",
        payload: {
          type: "game",
          title: "Hollow Knight",
          status: 2, // Completed
          platform: "PC",
          userPlatform: "Steam",
          hoursPlayed: 46,
          score: 10,
          studio: "Team Cherry",
          releaseYear: 2017,
          releaseDate: "2017-02-24T00:00:00Z",
          genres: "Метроидвания, Инди, Платформер",
          tags: "Халлоунест, Сложность, Атмосфера",
          description: "Классическая 2D-метроидвания в заброшенном подземном королевстве насекомых.",
          externalId: "367520",
          externalSource: "steam",
          externalRating: 9.5,
        },
        coverUrl: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/367520/library_600x900_2x.jpg",
        finishedMonthsAgo: 0,
      },
      {
        key: "starfield",
        payload: {
          type: "game",
          title: "Starfield",
          status: 4, // Dropped
          platform: "PC",
          userPlatform: "Steam",
          hoursPlayed: 18,
          score: 4,
          studio: "Bethesda Game Studios",
          releaseYear: 2023,
          releaseDate: "2023-09-06T00:00:00Z",
          genres: "RPG, Научная фантастика, Открытый мир",
          tags: "Космос, Планеты, Гринд",
          description: "Космическая RPG от авторов Skyrim и Fallout.",
          externalId: "1716740",
          externalSource: "steam",
          externalRating: 7.4,
        },
        coverUrl: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1716740/library_600x900_2x.jpg",
        dropReason: "grind",
        dropNotes: "Пустые процедурные планеты и бесконечные экраны загрузки.",
      },

      // Books (with ISBN & Publisher -> Studio!)
      {
        key: "dune",
        payload: {
          type: "book",
          title: "Дюна",
          author: "Фрэнк Герберт",
          studio: "АСТ",
          isbn: "978-5-17-083654-3",
          format: "book",
          status: 2, // Completed
          score: 10,
          totalPages: 704,
          releaseYear: 1965,
          releaseDate: "1965-08-01T00:00:00Z",
          genres: "Научная фантастика, Космоопера, Философия",
          tags: "Арракис, Пряность, Черви, Империя",
          description: "Монументальная научно-фантастическая сага о пустынной планете Арракис.",
          externalId: "OL893415W",
          externalSource: "openlibrary",
          externalRating: 8.9,
        },
        coverUrl: "https://covers.openlibrary.org/b/isbn/9780441172719-L.jpg",
        finishedMonthsAgo: 1,
        currentPage: 704,
      },
      {
        key: "crime",
        payload: {
          type: "book",
          title: "Преступление и наказание",
          author: "Фёдор Достоевский",
          studio: "Азбука",
          isbn: "978-5-389-04926-0",
          format: "book",
          status: 2, // Completed
          score: 9,
          totalPages: 608,
          releaseYear: 1866,
          releaseDate: "1866-01-01T00:00:00Z",
          genres: "Классика, Психологический роман, Детектив",
          tags: "Петербург, Философия, Совесть",
          description: "Классический роман о теории Раскольникова и муках совести.",
          externalId: "OL16724722W",
          externalSource: "openlibrary",
          externalRating: 8.8,
        },
        coverUrl: "https://covers.openlibrary.org/b/isbn/9780140449136-L.jpg",
        finishedMonthsAgo: 4,
        currentPage: 608,
      },
      {
        key: "threebody",
        payload: {
          type: "book",
          title: "Задача трёх тел",
          author: "Лю Цысинь",
          studio: "Эксмо",
          isbn: "978-5-04-099985-9",
          format: "book",
          status: 1, // InProgress
          score: 9,
          totalPages: 480,
          releaseYear: 2008,
          releaseDate: "2008-01-01T00:00:00Z",
          genres: "Научная фантастика, Твёрдая НФ",
          tags: "Космос, Трисолярис, Физика",
          description: "Первый контакт человечества с инопланетной цивилизацией Трисолярис.",
          externalId: "OL17342297W",
          externalSource: "openlibrary",
          externalRating: 8.5,
        },
        coverUrl: "https://covers.openlibrary.org/b/isbn/9780765377067-L.jpg",
        currentPage: 210,
      },
      {
        key: "book1984",
        payload: {
          type: "book",
          title: "1984",
          author: "Джордж Оруэлл",
          studio: "АСТ",
          isbn: "978-5-17-148844-4",
          format: "book",
          status: 0, // Planned
          totalPages: 320,
          releaseYear: 1949,
          releaseDate: addDays(now, 14).toISOString(),
          genres: "Антиутопия, Классика",
          tags: "Большой Брат, Океания, Тоталитаризм",
          description: "Роман-антиутопия о тоталитарном обществе под вечным наблюдением.",
          externalId: "OL1168083W",
          externalSource: "openlibrary",
          externalRating: 8.7,
        },
        coverUrl: "https://covers.openlibrary.org/b/isbn/9780451524935-L.jpg",
      },
    ];

    const createdMap = new Map();
    createdMap.set("noragami", noragami);

    for (const spec of mediaSpecs) {
      // Omit externalId/externalSource on POST so CreateMediaHandler doesn't enqueue background
      // enrichment jobs that could overwrite seeded covers/seasons; apply them in SQLite below.
      const { externalId, externalSource, ...cleanPayload } = spec.payload;
      const created = await apiJson("/api/media", "POST", cleanPayload);
      createdMap.set(spec.key, { ...created, _spec: spec, _ext: { externalId, externalSource } });
      if (spec.coverUrl) {
        const dl = await downloadBuffer(spec.coverUrl);
        if (dl) {
          await uploadCoverByBytes(created.id, dl.buf, `${spec.key}.jpg`, externalSource || "local", true);
        }
      }
      console.log(`  ✓ Created ${spec.payload.type}: ${spec.payload.title} (${created.id})`);
    }

    // -----------------------------------------------------------------------
    // 5. Create Lists (2 manual + 2 smart lists)
    // -----------------------------------------------------------------------
    const list1 = await apiJson("/api/lists", "POST", {
      name: "Золотая коллекция",
      description: "Лучшие произведения с высокими оценками и сильной атмосферой",
      icon: "star",
      color: "#c08a3e",
    });
    for (const k of ["noragami", "frieren", "fmab", "interstellar", "bg3", "berserk"]) {
      await apiJson(`/api/lists/${list1.id}/items`, "POST", { mediaId: createdMap.get(k).id });
    }

    const list2 = await apiJson("/api/lists", "POST", {
      name: "Марафон на выходные",
      description: "Тайтлы в планах и активном прохождении на ближайший уикенд",
      icon: "bookmark",
      color: "#4a72b8",
    });
    for (const k of ["noragami2", "severance", "threebody", "book1984"]) {
      await apiJson(`/api/lists/${list2.id}/items`, "POST", { mediaId: createdMap.get(k).id });
    }

    await apiJson("/api/lists", "POST", {
      name: "Шедевры 9+",
      description: "Умный список всех тайтлов с оценкой 9 и 10 баллов",
      icon: "sparkles",
      color: "#473bb8",
      smartQueryJson: JSON.stringify({ minScore: 9, sortBy: "score", sortOrder: "desc" }),
    });

    await apiJson("/api/lists", "POST", {
      name: "Короткие сериалы и аниме",
      description: "Запланированные и текущие шоу до 24 серий",
      icon: "flame",
      color: "#3f8f6b",
      smartQueryJson: JSON.stringify({ categories: ["anime", "tvshow"], maxEpisodes: 24 }),
    });
    console.log("  ✓ Created 4 custom & smart lists");

    // -----------------------------------------------------------------------
    // 6. Create Goals for Current Year
    // -----------------------------------------------------------------------
    await apiJson("/api/goals", "POST", {
      title: `Пройти 4 игры в ${curYear}`,
      description: "Закрыть ключевые сюжетные RPG и инди-хиты года",
      icon: "game",
      year: curYear,
      targetCount: 4,
      category: "game",
    });
    await apiJson("/api/goals", "POST", {
      title: `Посмотреть 5 аниме в ${curYear}`,
      description: "Классика от студии bones и свежие онгоинги",
      icon: "tv",
      year: curYear,
      targetCount: 5,
      category: "anime",
    });
    await apiJson("/api/goals", "POST", {
      title: `Прочитать 4 книги в ${curYear}`,
      description: "Научная фантастика и мировая классика",
      icon: "book",
      year: curYear,
      targetCount: 4,
      category: "book",
    });
    await apiJson("/api/goals", "POST", {
      title: `Закрыть 12 тайтлов за ${curYear}`,
      description: "Общий годовой вызов по всей библиотеке",
      icon: "trophy",
      year: curYear,
      targetCount: 12,
      category: "all",
    });
    console.log("  ✓ Created 4 yearly goals");

    // -----------------------------------------------------------------------
    // 7. Warm up Search Cache for "Noragami" & Navigation Categories
    // -----------------------------------------------------------------------
    try {
      await apiJson("/api/settings/navigation-categories", "PUT", [
        {
          id: "ranobe",
          label: "Ранобэ",
          icon: "book",
          parentType: "Book",
          matchKind: "format",
          matchValue: "light_novel",
        },
      ]);
    } catch {
      // non-fatal
    }

    console.log("🔍 Warming up search cache for 'Noragami'...");
    for (const t of ["anime", "manga"]) {
      try {
        const results = await apiJson(`/api/external/search?query=Noragami&type=${t}`);
        // Warm image-proxy cache for top covers so SearchModal opens instantly
        for (const r of (results || []).slice(0, 6)) {
          if (r.coverUrl && r.coverUrl.startsWith("http")) {
            await fetch(`${BASE_URL}/api/external/image-proxy?url=${encodeURIComponent(r.coverUrl)}`).catch(() => {});
          }
        }
      } catch {
        // non-fatal
      }
    }

    // -----------------------------------------------------------------------
    // 8. Stop server and enrich SQLite directly for fields not exposed by POST
    //    (CastJson, StaffJson, CreatorImageUrl, QuotesJson, Notes, RelatedMediaJson,
    //     RecommendationsJson, AchievementsJson, Franchises, Backdated Events,
    //     Calendar NextAutoRefreshAt, NeedsReview pending matches + duplicate conflict)
    // -----------------------------------------------------------------------
    await stopServer(srv);
    console.log("🗄️ Enriching SQLite database directly...");

    const db = new DatabaseSync(DB_PATH);

    // 8a. Franchise
    db.prepare(`INSERT OR REPLACE INTO Franchises (Id, Name, Description, CoverUrl) VALUES (?, ?, ?, ?)`).run(
      franchiseId,
      "Noragami (Бездомный бог)",
      "Франшиза Адатитоки о боге Ято, Хиёри Ики и синки Юкинэ",
      noragami.coverUrl?.split("?")[0] || null
    );

    // 8b. Update Noragami rich fields
    const noragamiIdUpper = noragami.id.toUpperCase();
    const quotesJson = JSON.stringify([
      {
        id: "q1",
        text: "Твоё желание услышано громко и чётко! Я — бог Ято, и за 5 иен исполню любую просьбу.",
        pageOrContext: "Сезон 1, Эпизод 1",
        createdAt: addDays(now, -12).toISOString(),
      },
      {
        id: "q2",
        text: "Даже если у бога нет собственного храма, он всё равно остаётся богом, пока о нём помнит хотя бы один человек.",
        pageOrContext: "Сезон 1, Эпизод 5",
        createdAt: addDays(now, -7).toISOString(),
      },
      {
        id: "q3",
        text: "Имя — это узы, связывающие душу с этим миром. Не потеряй себя, Юкинэ.",
        pageOrContext: "Сезон 1, Эпизод 9",
        createdAt: addDays(now, -2).toISOString(),
      },
    ]);

    const noragamiNotes =
      "Потрясающий баланс лёгкой комедии и мрачной японской мифологии.\n" +
      "Саундтрек Таку Ивасаки и постановка боёв от студии bones — на высоте с первой серии.\n" +
      "После первого сезона обязательно переключиться на Noragami Aragoto и мангу с 39 главы.";

    const linkedSourcesJson = JSON.stringify([
      {
        source: "AniList",
        externalId: "20447",
        url: "https://anilist.co/anime/20447",
        isPrimary: true,
        title: "Noragami",
        providedFields: ["Обложка", "Синопсис", "Персонажи", "Персонал", "Связанное", "Рекомендации", "Рейтинг"],
      },
      {
        source: "Shikimori",
        externalId: "20507",
        url: "https://shikimori.one/animes/20507-noragami",
        isPrimary: false,
        title: "Бездомный бог",
        providedFields: ["Название", "Синопсис", "Жанры", "Рейтинг"],
      },
      {
        source: "AnimeLib",
        externalId: "noragami",
        url: "https://anilib.me/ru/anime/noragami",
        isPrimary: false,
        title: "Бездомный бог",
        providedFields: ["Озвучка", "Рейтинг"],
      },
      {
        source: "Kitsu",
        externalId: "8016",
        url: "https://kitsu.app/anime/noragami",
        isPrimary: false,
        title: "Noragami",
        providedFields: ["Эпизоды", "Рейтинг"],
      },
    ]);

    db.prepare(`
      UPDATE MediaItems
      SET
        OriginalTitle = ?,
        CastJson = ?,
        StaffJson = ?,
        CreatorImageUrl = ?,
        Notes = ?,
        QuotesJson = ?,
        DetailedScoreJson = ?,
        RelatedMediaJson = ?,
        RelatedSource = ?,
        RecommendationsJson = ?,
        RecommendationsUpdatedAt = ?,
        LinkedSourcesJson = ?,
        FranchiseId = ?,
        FranchiseOrder = 1,
        StartedAt = ?,
        LastActivityAt = ?,
        NextAutoRefreshAt = NULL,
        ReleaseStatus = 'FINISHED',
        TranslatedSynopsis = ?,
        ExternalId = '20447',
        ExternalSource = 'anilist'
      WHERE Id = ?
    `).run(
      "ノラガミ",
      JSON.stringify(castList),
      JSON.stringify(staffList),
      creatorImageUrl,
      noragamiNotes,
      quotesJson,
      JSON.stringify({ story: 9, visuals: 9, music: 10, characters: 10 }),
      JSON.stringify(relatedList),
      "AniList",
      JSON.stringify(recList),
      toSqliteDate(now),
      linkedSourcesJson,
      franchiseId,
      toSqliteDate(addDays(now, -14)),
      toSqliteDate(addDays(now, -1)),
      "Ято — незначительный бог без святилища, мечтающий о миллионах последователей. За символические 5 иен он берётся за любую работу, пока не сталкивается с девушкой Хиёри и блудным духом Юкинэ.",
      noragamiIdUpper
    );

    // Link Noragami Aragoto & Noragami Manga to the same Franchise
    for (const fk of ["noragami2", "noragami_manga"]) {
      const fid = createdMap.get(fk).id.toUpperCase();
      db.prepare("UPDATE MediaItems SET FranchiseId = ? WHERE Id = ?").run(franchiseId, fid);
    }
    // Set Noragami Aragoto ReleaseDate in Sqlite format so Calendar backlog-deadlines catches it!
    db.prepare("UPDATE MediaItems SET ReleaseDate = ? WHERE Id = ?").run(
      toSqliteDate(addDays(now, 9)),
      createdMap.get("noragami2").id.toUpperCase()
    );
    // Set 1984 ReleaseDate in Sqlite format for Calendar
    db.prepare("UPDATE MediaItems SET ReleaseDate = ? WHERE Id = ?").run(
      toSqliteDate(addDays(now, 14)),
      createdMap.get("book1984").id.toUpperCase()
    );
    // Set NextAutoRefreshAt on current ongoing releases (Severance, Frieren, Noragami Manga)
    db.prepare("UPDATE MediaItems SET NextAutoRefreshAt = ? WHERE Id = ?").run(
      toSqliteDate(addDays(now, 6)),
      createdMap.get("severance").id.toUpperCase()
    );
    db.prepare("UPDATE MediaItems SET NextAutoRefreshAt = ? WHERE Id = ?").run(
      toSqliteDate(addDays(now, 8)),
      createdMap.get("frieren").id.toUpperCase()
    );
    db.prepare("UPDATE MediaItems SET NextAutoRefreshAt = ? WHERE Id = ?").run(
      toSqliteDate(addDays(now, 11)),
      createdMap.get("noragami_manga").id.toUpperCase()
    );

    // Update season episode progress (POST /api/media initializes CurrentEpisode to 0)
    const updateSeasonStmt = db.prepare(
      "UPDATE TvSeasons SET CurrentEpisode = ?, Status = ? WHERE TvShowId = ? AND SeasonNumber = ?"
    );
    updateSeasonStmt.run(2, 1, noragamiIdUpper, 1);
    updateSeasonStmt.run(18, 1, createdMap.get("frieren").id.toUpperCase(), 1);
    updateSeasonStmt.run(64, 2, createdMap.get("fmab").id.toUpperCase(), 1);
    updateSeasonStmt.run(11, 4, createdMap.get("kimetsu").id.toUpperCase(), 1);
    updateSeasonStmt.run(7, 2, createdMap.get("breakingbad").id.toUpperCase(), 1);
    updateSeasonStmt.run(13, 2, createdMap.get("breakingbad").id.toUpperCase(), 2);
    updateSeasonStmt.run(13, 2, createdMap.get("breakingbad").id.toUpperCase(), 3);
    updateSeasonStmt.run(9, 2, createdMap.get("severance").id.toUpperCase(), 1);
    updateSeasonStmt.run(4, 1, createdMap.get("severance").id.toUpperCase(), 2);
    updateSeasonStmt.run(5, 3, createdMap.get("tlou").id.toUpperCase(), 1);

    // Ensure manga progress is persisted
    db.prepare("UPDATE MediaItems SET CurrentChapter = 45, CurrentVolume = 12 WHERE Id = ?").run(
      createdMap.get("noragami_manga").id.toUpperCase()
    );
    db.prepare("UPDATE MediaItems SET CurrentChapter = 364, CurrentVolume = 41 WHERE Id = ?").run(
      createdMap.get("berserk").id.toUpperCase()
    );
    db.prepare("UPDATE MediaItems SET CurrentChapter = 97, CurrentVolume = 11 WHERE Id = ?").run(
      createdMap.get("chainsaw").id.toUpperCase()
    );

    // Update book CurrentPage, drop reasons, finished dates, and game achievements
    for (const [key, entry] of createdMap.entries()) {
      if (key === "noragami") continue;
      const spec = entry._spec;
      const idUp = entry.id.toUpperCase();
      if (entry._ext?.externalId || entry._ext?.externalSource) {
        db.prepare("UPDATE MediaItems SET ExternalId = ?, ExternalSource = ? WHERE Id = ?").run(
          entry._ext.externalId || null,
          entry._ext.externalSource || null,
          idUp
        );
      }
      if (spec.currentPage != null) {
        db.prepare("UPDATE MediaItems SET CurrentPage = ? WHERE Id = ?").run(spec.currentPage, idUp);
      }
      if (spec.dropReason) {
        db.prepare("UPDATE MediaItems SET DropReason = ?, DropNotes = ? WHERE Id = ?").run(
          spec.dropReason,
          spec.dropNotes || null,
          idUp
        );
      }
      if (spec.achievements) {
        db.prepare("UPDATE MediaItems SET AchievementsJson = ? WHERE Id = ?").run(
          JSON.stringify(spec.achievements),
          idUp
        );
      }
      if (spec.finishedMonthsAgo !== undefined) {
        const finDate = new Date(Date.UTC(curYear, curMonth - spec.finishedMonthsAgo, 10 + (spec.finishedMonthsAgo * 3)));
        const startDate = addDays(finDate, -14);
        db.prepare("UPDATE MediaItems SET StartedAt = ?, FinishedAt = ?, LastActivityAt = ? WHERE Id = ?").run(
          toSqliteDate(startDate),
          toSqliteDate(finDate),
          toSqliteDate(finDate),
          idUp
        );
      }
    }

    // 8c. Populate rich History Events across multiple months with varied natural times of day
    db.prepare("DELETE FROM Events").run();
    const historyEvents = [
      { id: createdMap.get("noragami").id, type: 3, oldVal: "1", newVal: "2", daysAgo: 0, hour: 21, minute: 35 },
      { id: createdMap.get("bg3").id, type: 3, oldVal: "118", newVal: "125", daysAgo: 1, hour: 23, minute: 8 },
      { id: createdMap.get("severance").id, type: 3, oldVal: "3", newVal: "4", daysAgo: 2, hour: 20, minute: 12 },
      { id: createdMap.get("hollow").id, type: 1, oldVal: "1", newVal: "2", daysAgo: 3, hour: 18, minute: 45 },
      { id: createdMap.get("hollow").id, type: 2, oldVal: "0", newVal: "10", daysAgo: 3, hour: 18, minute: 47 },
      { id: createdMap.get("threebody").id, type: 3, oldVal: "165", newVal: "210", daysAgo: 5, hour: 14, minute: 20 },
      { id: createdMap.get("noragami_manga").id, type: 3, oldVal: "38", newVal: "45", daysAgo: 7, hour: 19, minute: 15 },
      { id: createdMap.get("noragami").id, type: 0, oldVal: null, newVal: "Бездомный бог", daysAgo: 14, hour: 12, minute: 5 },
      { id: createdMap.get("starfield").id, type: 1, oldVal: "1", newVal: "4", daysAgo: 19, hour: 22, minute: 18 },
      { id: createdMap.get("fmab").id, type: 1, oldVal: "1", newVal: "2", daysAgo: 28, hour: 20, minute: 41 },
      { id: createdMap.get("fmab").id, type: 2, oldVal: "0", newVal: "10", daysAgo: 28, hour: 20, minute: 43 },
      { id: createdMap.get("dune").id, type: 1, oldVal: "1", newVal: "2", daysAgo: 35, hour: 16, minute: 52 },
      { id: createdMap.get("dune").id, type: 2, oldVal: "0", newVal: "10", daysAgo: 35, hour: 16, minute: 54 },
      { id: createdMap.get("interstellar").id, type: 1, oldVal: "0", newVal: "2", daysAgo: 42, hour: 23, minute: 19 },
      { id: createdMap.get("yourname").id, type: 1, oldVal: "1", newVal: "2", daysAgo: 58, hour: 19, minute: 48 },
      { id: createdMap.get("cp2077").id, type: 1, oldVal: "1", newVal: "2", daysAgo: 64, hour: 15, minute: 33 },
      { id: createdMap.get("berserk").id, type: 1, oldVal: "1", newVal: "2", daysAgo: 72, hour: 21, minute: 7 },
      { id: createdMap.get("breakingbad").id, type: 1, oldVal: "1", newVal: "2", daysAgo: 95, hour: 22, minute: 14 },
      { id: createdMap.get("crime").id, type: 1, oldVal: "1", newVal: "2", daysAgo: 118, hour: 17, minute: 26 },
      { id: createdMap.get("inception").id, type: 1, oldVal: "0", newVal: "2", daysAgo: 130, hour: 13, minute: 50 },
    ];
    const insertEvt = db.prepare(
      "INSERT INTO Events (Id, MediaId, Type, OldValue, NewValue, CreatedAt) VALUES (?, ?, ?, ?, ?, ?)"
    );
    for (const ev of historyEvents) {
      const evtDate = addDays(now, -ev.daysAgo);
      evtDate.setUTCHours(ev.hour, ev.minute, (ev.minute * 7) % 60, 0);
      insertEvt.run(
        upperUuid(),
        ev.id.toUpperCase(),
        ev.type,
        ev.oldVal,
        ev.newVal,
        toSqliteDate(evtDate)
      );
    }
    console.log(`  ✓ Seeded ${historyEvents.length} history events across 4+ months`);

    // 8d. Seed NeedsReview records (SyncStatus = 3) for BackgroundJobsModal -> Review tab!
    const steinsGateAL = aniListExtra.get(9253);
    const tokyoGhoulAL = aniListExtra.get(85611);

    const rev1Id = upperUuid();
    const rev1Cover = await saveLocalAsset(rev1Id, "pending", "cand1", steinsGateAL?.coverImage?.extraLarge || noragamiAL?.coverImage?.extraLarge);
    const rev1Cover2 = await saveLocalAsset(rev1Id, "pending", "cand2", aniListExtra.get(154587)?.coverImage?.large || noragamiAL?.coverImage?.large);
    const rev1Candidates = [
      {
        externalId: "9253",
        externalSource: "anilist",
        title: "Steins;Gate",
        originalTitle: "シュタインズ・ゲート",
        romajiTitle: "Steins;Gate",
        coverUrl: rev1Cover,
        description: "Самопровозглашённый безумный учёный Ринтаро Окабэ случайно изобретает способ отправлять сообщения в прошлое.",
        releaseYear: 2011,
        type: "anime",
        studio: "White Fox",
        totalCount: 24,
        rating: 9.1,
        ratingVotes: 380000,
        genres: ["Sci-Fi", "Thriller", "Psychological"],
      },
      {
        externalId: "21127",
        externalSource: "shikimori",
        title: "Врата Штейна 0 (Steins;Gate 0)",
        originalTitle: "シュタインズ・ゲート ゼロ",
        romajiTitle: "Steins;Gate 0",
        coverUrl: rev1Cover2 || rev1Cover,
        description: "Альтернативная мировая линия, в которой Окабэ не смог спасти Курису.",
        releaseYear: 2018,
        type: "anime",
        studio: "White Fox",
        totalCount: 23,
        rating: 8.5,
        ratingVotes: 190000,
        genres: ["Sci-Fi", "Thriller"],
      },
    ];

    const rev2Id = upperUuid();
    const rev2Cover = await saveLocalAsset(rev2Id, "pending", "cand1", tokyoGhoulAL?.coverImage?.extraLarge || aniListExtra.get(30002)?.coverImage?.large);
    const rev2Candidates = [
      {
        externalId: "85611",
        externalSource: "anilist",
        title: "Токийский гуль (Tokyo Ghoul)",
        originalTitle: "東京喰種トーキョーグール",
        romajiTitle: "Tokyo Ghoul",
        coverUrl: rev2Cover,
        description: "Студент Кэн Канэки после несчастного случая становится наполовину гулем.",
        releaseYear: 2014,
        type: "manga",
        author: "Sui Ishida",
        chapters: 144,
        volumes: 14,
        totalCount: 144,
        mangaFormat: "manga",
        countryOfOrigin: "JP",
        rating: 8.5,
        ratingVotes: 155000,
        genres: ["Action", "Horror", "Supernatural"],
      },
      {
        externalId: "85612",
        externalSource: "mangadex",
        title: "Токийский гуль:re (Tokyo Ghoul:re)",
        originalTitle: "東京喰種:re",
        romajiTitle: "Tokyo Ghoul:re",
        coverUrl: rev2Cover,
        description: "Продолжение истории спустя два года после событий оригинала.",
        releaseYear: 2014,
        type: "manga",
        author: "Sui Ishida",
        chapters: 179,
        volumes: 16,
        totalCount: 179,
        mangaFormat: "manga",
        countryOfOrigin: "JP",
        rating: 8.3,
        ratingVotes: 120000,
        genres: ["Action", "Drama", "Horror"],
      },
    ];

    const rev3Id = upperUuid();
    const dupConflict = {
      conflictType: "ExternalId",
      existingMediaId: noragamiIdUpper,
      existingTitle: "Бездомный бог",
      incomingSource: "Shikimori",
      incomingExternalId: "20507",
      incomingTitle: "Noragami (Импорт из списка)",
    };

    const insertReviewStmt = db.prepare(`
      INSERT INTO MediaItems (
        Id, Title, Status, SyncStatus, CreatedAt, UpdatedAt, AutoRefreshIntervalDays,
        IsCustomEdited, MediaType, TvShow_IsAnime, TvShow_RomajiTitle, Manga_RomajiTitle,
        Manga_Author, ReleaseYear, ImportSource, PendingMatchesJson, TotalChapters, CurrentChapter, CoverUrl
      ) VALUES (?, ?, ?, 3, ?, ?, 7, 0, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `);

    insertReviewStmt.run(
      rev1Id,
      "Врата Штейна",
      0,
      toSqliteDate(addDays(now, -1)),
      toSqliteDate(now),
      "TvShow",
      1,
      "Steins;Gate",
      null,
      null,
      2011,
      "Shikimori",
      JSON.stringify(rev1Candidates),
      null,
      null,
      rev1Cover
    );

    insertReviewStmt.run(
      rev2Id,
      "Токийский гуль",
      1,
      toSqliteDate(addDays(now, -1)),
      toSqliteDate(now),
      "Manga",
      null,
      null,
      "Tokyo Ghoul",
      "Sui Ishida",
      2014,
      "MangaLib",
      JSON.stringify(rev2Candidates),
      144,
      36,
      rev2Cover
    );

    insertReviewStmt.run(
      rev3Id,
      "Noragami (Импорт из списка)",
      1,
      toSqliteDate(now),
      toSqliteDate(now),
      "TvShow",
      1,
      "Noragami",
      null,
      null,
      2014,
      "Shikimori",
      JSON.stringify(dupConflict),
      null,
      null,
      noragami.coverUrl?.split("?")[0] || null
    );
    console.log("  ✓ Seeded 3 NeedsReview entries (2 ambiguous + 1 duplicate conflict)");

    db.close();
    console.log(`✅ Dev-DB successfully created at: ${DB_PATH}`);
  } finally {
    await stopServer(srv);
  }
}

main().catch((err) => {
  console.error("❌ Seeding failed:", err);
  process.exit(1);
});
