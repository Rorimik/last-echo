// Serves Last Echo's web build (C:\MihaiProjects\last-echo\export\web) on 127.0.0.1:8060, for the
// dev tunnel that last-echo-iphone.ps1 hosts. Only this machine can reach it directly, so Windows
// Firewall never asks; the iPhone comes in through the tunnel's https address.
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, join, normalize } from "node:path";

const ROOT = "C:\\MihaiProjects\\last-echo\\export\\web";
const PORT = Number(process.argv[2] ?? 8060);
const TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".wasm": "application/wasm",
  ".pck": "application/octet-stream",
  ".png": "image/png",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".json": "application/json",
};

createServer(async (req, res) => {
  const path = decodeURIComponent(new URL(req.url, "http://x").pathname);
  const file = normalize(join(ROOT, path === "/" ? "index.html" : path));
  if (!file.startsWith(ROOT)) return res.writeHead(403).end();
  try {
    const body = await readFile(file);
    // no-cache: Safari asks again each time, so a new build shows on the next reload.
    res.writeHead(200, { "Content-Type": TYPES[extname(file)] ?? "application/octet-stream", "Cache-Control": "no-cache" });
    res.end(body);
  } catch {
    res.writeHead(404).end("Not found");
  }
}).listen(PORT, "127.0.0.1", () => console.log(`Last Echo web build on http://127.0.0.1:${PORT}`));
