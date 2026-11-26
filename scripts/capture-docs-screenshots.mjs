#!/usr/bin/env node
/**
 * Captures all 31 full-page PNG screenshots of Tsundoku UI into docs/images/
 * using a seeded Dev-DB (recreated via scripts/seed-dev-db.mjs by default).
 */

import { spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..");

function printHelp() {
  console.log(`Usage: node scripts/capture-docs-screenshots.mjs [options]

Options:
  --data-dir <path>  Dev-DB directory (default: data-dev)
  --out-dir <path>   Output screenshot directory (default: docs/images)
  --port <port>      Backend port during capture (default: 5199)
  --skip-seed        Reuse existing <data-dir>/tracker.db if present
  -h, --help         Show this help message`);
}

function parseArgs(argv) {
  let dataDir = path.join(ROOT, "data-dev");
  let outDir = path.join(ROOT, "docs", "images");
  let port = 5199;
  let skipSeed = false;
  let help = false;
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "-h" || a === "--help") {
      help = true;
    } else if (a === "--data-dir" && argv[i + 1]) {
      dataDir = path.resolve(ROOT, argv[++i]);
    } else if (a.startsWith("--data-dir=")) {
      dataDir = path.resolve(ROOT, a.slice("--data-dir=".length));
    } else if (a === "--out-dir" && argv[i + 1]) {
      outDir = path.resolve(ROOT, argv[++i]);
    } else if (a.startsWith("--out-dir=")) {
      outDir = path.resolve(ROOT, a.slice("--out-dir=".length));
    } else if (a === "--port" && argv[i + 1]) {
      port = Number(argv[++i]) || port;
    } else if (a.startsWith("--port=")) {
      port = Number(a.slice("--port=".length)) || port;
    } else if (a === "--skip-seed") {
      skipSeed = true;
    }
  }
  return { dataDir, outDir, port, skipSeed, help };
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
  return { cmd: "dotnet", args: ["run", "--project", path.join(ROOT, "MediaTracker.Server"), "--"] };
}

function runCommand(cmd, args, cwd, env = process.env) {
  return new Promise((resolve, reject) => {
    const child = spawn(cmd, args, {
      cwd,
      env,
      stdio: "inherit",
      shell: process.platform === "win32" && !cmd.endsWith(".exe"),
    });
    child.on("error", reject);
    child.on("exit", (code) => {
      if (code === 0) resolve();
      else reject(new Error(`${cmd} ${args.join(" ")} exited with code ${code}`));
    });
  });
}

async function waitForServer(url, timeoutMs = 30000) {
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
  throw new Error(`Backend did not become ready at ${url} within ${timeoutMs}ms`);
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

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  if (opts.help) {
    printHelp();
    return;
  }

  const dbPath = path.join(opts.dataDir, "tracker.db");
  if (!opts.skipSeed || !fs.existsSync(dbPath)) {
    console.log(`==> Seeding Dev-DB in ${opts.dataDir}...`);
    await runCommand(
      process.execPath,
      [path.join(__dirname, "seed-dev-db.mjs"), "--data-dir", opts.dataDir, "--port", String(opts.port - 1)],
      ROOT
    );
  }

  const srvCmd = resolveServerCommand();
  const baseUrl = `http://127.0.0.1:${opts.port}`;
  console.log(`==> Starting Tsundoku backend on ${baseUrl}...`);
  const srvProc = spawn(
    srvCmd.cmd,
    [...srvCmd.args, "--headless", "--data-dir", opts.dataDir, "--port", String(opts.port)],
    { cwd: ROOT, stdio: "inherit" }
  );

  try {
    await waitForServer(baseUrl);
    fs.mkdirSync(opts.outDir, { recursive: true });
    console.log(`==> Running Flutter screenshot runner -> ${opts.outDir}`);
    await runCommand(
      "flutter",
      ["test", "test/screenshots/docs_screenshots_test.dart"],
      path.join(ROOT, "tsundoku-flutter"),
      {
        ...process.env,
        TSUNDOKU_SCREENSHOT_BASE_URL: baseUrl,
        TSUNDOKU_SCREENSHOT_OUT_DIR: opts.outDir,
      }
    );

    const pngs = fs.readdirSync(opts.outDir).filter((f) => f.endsWith(".png")).sort();
    console.log(`==> Verified ${pngs.length} PNG screenshots in ${opts.outDir}`);
  } finally {
    await stopServer(srvProc);
  }
}

main().catch((err) => {
  console.error("❌ Screenshot capture failed:", err);
  process.exit(1);
});
