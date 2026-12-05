// Naadam Chaos — Hall of Titles API (Express + MongoDB)
// Every champion's titles are saved in MongoDB, so titles grow forever.
//
// Routes:
//   GET  /api/health          -> is the database connected?
//   GET  /api/titles          -> champions, most wins first
//   GET  /api/titles/:name    -> one champion
//   POST /api/titles          -> { name, title, event } add a new title
//
// Runs on Vercel as a serverless function. Locally: `npm run dev`.
// Needs the MONGODB_URI environment variable.
// Tests: `node tests/api_test.js` (fake database, no MongoDB needed).

const express = require("express");
const { MongoClient } = require("mongodb");

const app = express();
app.disable("x-powered-by");
// strict: only objects/arrays. Small limit: titles are short.
app.use(express.json({ limit: "4kb", strict: true }));

// Allow the game (also when run from the Godot editor) to call the API.
app.use((req, res, next) => {
  res.setHeader("Access-Control-Allow-Origin", "*");
  res.setHeader("Access-Control-Allow-Methods", "GET,POST,OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type");
  res.setHeader("Cache-Control", "no-store"); // live data: never cache (also stops cache poisoning)
  res.setHeader("X-Content-Type-Options", "nosniff");
  if (req.method === "OPTIONS") return res.sendStatus(204);
  next();
});

// Reuse one connection between requests (important on serverless).
let clientPromise = null;
let indexesMade = false;
async function db() {
  if (app.locals.testDb) return app.locals.testDb; // tests plug in a fake database
  const uri = process.env.MONGODB_URI;
  if (!uri) throw new Error("MONGODB_URI is not set");
  if (!clientPromise) {
    clientPromise = new MongoClient(uri, { serverSelectionTimeoutMS: 6000 }).connect();
    clientPromise.catch(() => { clientPromise = null; });
  }
  const d = (await clientPromise).db(process.env.MONGODB_DB || "naadam_chaos");
  if (!indexesMade) {
    indexesMade = true;
    // Rate-limit rows delete themselves after 2 minutes.
    d.collection("rate").createIndex({ at: 1 }, { expireAfterSeconds: 120 }).catch(() => {});
  }
  return d;
}

const EVENTS = ["bokh", "archery", "horse"];

// Invisible characters: control codes, soft hyphen, zero-width, direction
// tricks (RTL override), word joiners, BOM, variation selectors, Hangul
// fillers, tag characters. Written with \u escapes so this file has no
// hidden characters in it.
const INVISIBLE = /[\u0000-\u001f\u007f-\u009f­͏؜ᅟᅠ឴឵᠋-᠏​-‏‪-‮⁠-⁯ㅤ︀-️﻿ﾠ￰-￻]|\udb40[\udc00-\udfff]/g;

// Clean text from players: only real strings, one Unicode form (NFKC), no
// invisible characters, no HTML brackets, single spaces, and a length limit
// counted in characters (never cuts an emoji in half).
// Every regex here is a simple character class: no nested repeats, no ReDoS.
function clean(s, max) {
  if (typeof s !== "string") return "";
  s = s.slice(0, max * 4) // cut huge strings before doing any work
    .normalize("NFKC")
    .replace(INVISIBLE, "")
    .replace(/[<>]/g, "")
    .replace(/\s+/g, " ")
    .trim();
  return Array.from(s).slice(0, max).join("").trim();
}
// One key per champion, so "ANAR", "anar", "Ａｎａｒ" and "An" + zero-width + "ar"
// are the same person (the Spotify 2013 Unicode username bug).
const keyOf = (name) => clean(name, 24).toLowerCase().normalize("NFKC");

// Do not send database error details to strangers.
function fail(res, e) {
  console.error(e);
  res.status(500).json({ error: "Server error. Try again soon." });
}

// Rate limit for saving titles: 10 per minute per visitor.
// The IP comes from Vercel's own header, which Vercel sets itself (clients
// can't fake it). A client's own X-Forwarded-For is never trusted.
function visitorIp(req) {
  const ip = req.headers["x-vercel-forwarded-for"] || req.headers["x-real-ip"] ||
    (req.socket && req.socket.remoteAddress) || "unknown";
  return String(ip).split(",")[0].trim().slice(0, 64);
}
const LIMIT_PER_MIN = 10;
async function tooMany(d, req) {
  const minute = Math.floor(Date.now() / 60000);
  const r = await d.collection("rate").findOneAndUpdate(
    { _id: visitorIp(req) + ":" + minute },
    { $inc: { n: 1 }, $setOnInsert: { at: new Date() } },
    { upsert: true, returnDocument: "after" }
  );
  const doc = r && r.value !== undefined ? r.value : r; // driver v5 vs v6
  return !!doc && doc.n > LIMIT_PER_MIN;
}

app.get("/api/health", async (req, res) => {
  try {
    const d = await db();
    await d.command({ ping: 1 });
    const champions = await d.collection("champions").countDocuments();
    res.json({ ok: true, database: "connected", champions });
  } catch (e) {
    console.error(e);
    res.status(500).json({ ok: false, database: "not connected" });
  }
});

app.get("/api/titles", async (req, res) => {
  try {
    const n = parseInt(String(req.query.limit), 10);
    const limit = Math.max(1, Math.min(Number.isFinite(n) ? n : 30, 100));
    const ev = typeof req.query.event === "string" && EVENTS.includes(req.query.event) ? req.query.event : null;
    const list = await (await db()).collection("champions")
      .find(ev ? { events: ev } : {}, { projection: { _id: 0, key: 0 } })
      .sort({ wins: -1, updatedAt: -1 })
      .limit(limit)
      .toArray();
    res.json(list);
  } catch (e) {
    fail(res, e);
  }
});

app.get("/api/titles/:name", async (req, res) => {
  try {
    const key = keyOf(req.params.name);
    if (!key) return res.status(400).json({ error: "Name is needed" });
    const one = await (await db()).collection("champions")
      .findOne({ key }, { projection: { _id: 0, key: 0 } });
    if (!one) return res.status(404).json({ error: "No champion with this name yet" });
    res.json(one);
  } catch (e) {
    fail(res, e);
  }
});

app.post("/api/titles", async (req, res) => {
  const body = req.body && typeof req.body === "object" && !Array.isArray(req.body) ? req.body : {};
  // Read only the body's own fields, so a "__proto__" key can't sneak values in.
  const own = (k) => (Object.prototype.hasOwnProperty.call(body, k) ? body[k] : undefined);
  const name = clean(own("name"), 24);
  const title = clean(own("title"), 160);
  const event = EVENTS.includes(own("event")) ? own("event") : "bokh";
  const key = keyOf(name);
  if (!name || !title || !key) return res.status(400).json({ error: "name and title are needed" });
  try {
    const d = await db();
    if (await tooMany(d, req)) return res.status(429).json({ error: "Too many titles. Wait a minute." });
    const now = new Date();
    const result = await d.collection("champions").findOneAndUpdate(
      { key },
      {
        $setOnInsert: { key, name, firstWin: now },
        $set: { updatedAt: now, lastTitle: title },
        $inc: { wins: 1 },
        $addToSet: { events: event },
        // newest first, keep the last 20 titles
        $push: { titles: { $each: [{ title, event, at: now }], $position: 0, $slice: 20 } },
      },
      { upsert: true, returnDocument: "after", projection: { _id: 0, key: 0 } }
    );
    res.status(201).json(result && result.value !== undefined ? result.value : result);
  } catch (e) {
    fail(res, e);
  }
});

app.use("/api", (req, res) => res.status(404).json({ error: "Not found" }));

// Bad JSON or anything else: short answer, no stack trace.
app.use((err, req, res, next) => {
  if (err && err.type === "entity.parse.failed") return res.status(400).json({ error: "Bad JSON" });
  if (err && err.type === "entity.too.large") return res.status(413).json({ error: "Too big" });
  fail(res, err);
});

module.exports = app;
module.exports.clean = clean;
module.exports.keyOf = keyOf;

// Local run: node api/index.js
if (require.main === module) {
  const port = process.env.PORT || 3000;
  app.listen(port, () => console.log(`Hall of Titles API on http://localhost:${port}`));
}
