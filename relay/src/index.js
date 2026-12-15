// aizen-relay — minimal HTTP relay that fronts an XHTTP/VLESS Xray backend.
// Pure Node, zero dependencies. Written from scratch for the aizen project.
// Design goal: on the PaaS it looks like an ordinary Node web app; to the
// censor's DPI the client<->relay leg is plain HTTPS to the PaaS domain.

import http from "node:http";
import { pipeline } from "node:stream/promises";
import { Readable } from "node:stream";
import { timingSafeEqual } from "node:crypto";

const TARGET_BASE   = (process.env.TARGET_BASE   || "").replace(/\/+$/, "");
const PUBLIC_PATH   = norm(process.env.PUBLIC_PATH   || "/assets");
const UPSTREAM_PATH = norm(process.env.UPSTREAM_PATH || PUBLIC_PATH);
const RELAY_KEY     = (process.env.RELAY_KEY || "").trim();
const MAX_INFLIGHT  = int(process.env.MAX_INFLIGHT, 512, 1);
const PORT          = int(process.env.PORT, 8080, 1);

// Only ordinary browser headers travel upstream. Everything that could out the
// relay (hop-by-hop, any forwarded-for / real-ip, via) is dropped, never re-added.
const PASS_EXACT = new Set([
  "accept", "accept-encoding", "accept-language", "cache-control",
  "content-length", "content-type", "pragma", "range", "referer", "user-agent",
]);
const PASS_PREFIX = ["sec-ch-", "sec-fetch-"];
const DROP = new Set([
  "host", "connection", "proxy-connection", "keep-alive", "via", "te",
  "trailer", "transfer-encoding", "upgrade", "forwarded", "x-forwarded-for",
  "x-forwarded-host", "x-forwarded-proto", "x-forwarded-port", "x-real-ip",
  "proxy-authenticate", "proxy-authorization", "cf-connecting-ip",
]);

let inFlight = 0;

const server = http.createServer(async (req, res) => {
  let path = "/";
  try { path = norm(new URL(req.url, "http://x").pathname); } catch {}

  // Anything that is not the hidden relay path just looks like a quiet web app.
  if (path !== PUBLIC_PATH && !path.startsWith(PUBLIC_PATH + "/")) return decoy(res, path);

  if (!TARGET_BASE) return decoy(res, path);            // never reveal misconfig
  if (req.method !== "POST" && req.method !== "GET" && req.method !== "HEAD")
    return decoy(res, path);

  if (RELAY_KEY) {
    const got = String(req.headers["x-relay-key"] || "");
    if (!safeEqual(got, RELAY_KEY)) return decoy(res, path);  // wrong key = decoy, not 403
  }

  if (inFlight >= MAX_INFLIGHT) { res.writeHead(503); return res.end(); }
  inFlight++;

  try {
    const tail = path.slice(PUBLIC_PATH.length);
    const search = (req.url.split("?")[1] ? "?" + req.url.split("?")[1] : "");
    const target = TARGET_BASE + UPSTREAM_PATH + tail + search;

    const headers = {};
    for (const [k, v] of Object.entries(req.headers)) {
      const l = k.toLowerCase();
      if (DROP.has(l) || l === "x-relay-key") continue;
      if (PASS_EXACT.has(l) || PASS_PREFIX.some(p => l.startsWith(p))) headers[l] = v;
    }

    const hasBody = req.method === "POST";
    const opts = { method: req.method, headers, redirect: "manual" };
    if (hasBody) { opts.body = Readable.toWeb(req); opts.duplex = "half"; }

    const up = await fetch(target, opts);
    res.statusCode = up.status;
    for (const [k, v] of up.headers.entries()) {
      const l = k.toLowerCase();
      if (l === "transfer-encoding" || l === "connection") continue;
      try { res.setHeader(k, v); } catch {}
    }
    if (!up.body) res.end();
    else await pipeline(Readable.fromWeb(up.body), res);
  } catch {
    if (!res.headersSent) { res.writeHead(502); res.end(); }  // no error text leaked
  } finally {
    inFlight = Math.max(0, inFlight - 1);
  }
});

server.keepAliveTimeout = 75_000;
server.headersTimeout   = 80_000;
server.listen(PORT);   // no identifying banner in logs

// A plausible, boring web response for every non-relay request.
function decoy(res, path) {
  if (path === "/" || path === "/index.html") {
    const html = "<!doctype html><title>It works</title>" +
      "<h1>It works!</h1><p>This is the default web page for this server.</p>";
    res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
    return res.end(html);
  }
  res.writeHead(404, { "content-type": "text/html; charset=utf-8" });
  res.end("<!doctype html><title>404 Not Found</title><h1>Not Found</h1>");
}

function safeEqual(a, b) {
  const A = Buffer.from(a), B = Buffer.from(b);
  if (A.length !== B.length) return false;
  try { return timingSafeEqual(A, B); } catch { return false; }
}
function norm(p) {
  if (!p) return "/";
  p = String(p).replace(/\/{2,}/g, "/");
  if (!p.startsWith("/")) p = "/" + p;
  if (p.length > 1 && p.endsWith("/")) p = p.slice(0, -1);
  return p;
}
function int(raw, def, min) {
  const v = Number(raw);
  return Number.isFinite(v) && v >= min ? Math.trunc(v) : def;
}
