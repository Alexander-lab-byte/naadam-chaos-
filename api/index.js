// Naadam Chaos — game backend (Express + MongoDB)
// Hall of Titles + match history + live Naadam stats + lifetime ranks.
//
// Routes:
//   GET  /api/health              -> is the database connected?
//   GET  /api/titles              -> champions, most wins first (each with a rank)
//   GET  /api/titles/:name        -> one champion
//   POST /api/titles              -> { name, title, event } add a title (old game builds)
//   POST /api/matches             -> a finished match: saves the match, the winner's
//                                    title, both players' records and the live stats
//   GET  /api/matches             -> latest matches (?event=bokh&limit=10)
//   GET  /api/champions/:name     -> profile: rank, wins/losses, favourite мэх, last matches
//   GET  /api/stats               -> live stats: which мэх win, knee/elbow/back falls...
//
// Data (MongoDB):
//   champions  one document per player name (key = cleaned, lower-case name)
//   matches    one document per finished match
//   stats      one document per event. Every match adds to its counters with $inc
//              (MongoDB "computed pattern"): the Hall reads the stats in one quick
//              lookup instead of scanning every match on every refresh.
//   rate       rate-limit counters, deleted by a TTL index after 2 minutes
//
// Runs on Vercel as a serverless function. Locally: `npm run dev`.
// Needs the MONGODB_URI environment variable.
// Tests: `node tests/api_test.js` (fake database, no MongoDB needed).

const express = require("express");
const { MongoClient } = require("mongodb");

const app = express();
app.disable("x-powered-by");
// strict: only objects/arrays. Small limit: a match report is about 1 KB.
app.use(express.json({ limit: "8kb", strict: true }));

// Who may call the API from a browser: only our own pages (the live site, its
// Vercel previews and a local test server). Pages on the same site need no CORS;
// the Godot editor is not a browser, so it sends no Origin at all.
// Other websites get no CORS headers and their POSTs are refused (no cross-site spam).
const OK_ORIGIN = /^(https:\/\/naadam-chaos(-[a-z0-9-]+)?\.vercel\.app|http:\/\/localhost(:[0-9]{1,5})?)$/;
app.use((req, res, next) => {
  const origin = typeof req.headers.origin === "string" ? req.headers.origin : "";
  const host = String(req.headers["x-forwarded-host"] || req.headers.host || "");
  const sameSite = !!host && (origin === "https://" + host || origin === "http://" + host); // also a custom domain
  const allowed = !origin || sameSite || OK_ORIGIN.test(origin);
  if (origin && allowed) {
    res.setHeader("Access-Control-Allow-Origin", origin);
    res.setHeader("Access-Control-Allow-Methods", "GET,POST,OPTIONS");
    res.setHeader("Access-Control-Allow-Headers", "Content-Type");
  }
  res.setHeader("Vary", "Origin");
  res.setHeader("Cache-Control", "no-store"); // live data: never cache (also stops cache poisoning)
  res.setHeader("X-Content-Type-Options", "nosniff");
  if (req.method === "OPTIONS") return res.sendStatus(allowed ? 204 : 403);
  if (req.method === "POST" && !allowed) return res.status(403).json({ error: "Not allowed from this website" });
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
    const quiet = () => {};
    // Rate-limit rows delete themselves after 2 minutes.
    d.collection("rate").createIndex({ at: 1 }, { expireAfterSeconds: 120 }).catch(quiet);
    // The Hall list, profiles and the match feed all read by these fields.
    d.collection("champions").createIndex({ key: 1 }).catch(quiet);
    d.collection("champions").createIndex({ wins: -1, updatedAt: -1 }).catch(quiet);
    d.collection("matches").createIndex({ at: -1 }).catch(quiet);
    d.collection("matches").createIndex({ "winner.key": 1, at: -1 }).catch(quiet);
    d.collection("matches").createIndex({ "loser.key": 1, at: -1 }).catch(quiet);
  }
  return d;
}

const EVENTS = ["bokh", "archery", "horse"];
const hasOwn = (o, k) => !!o && typeof o === "object" && Object.prototype.hasOwnProperty.call(o, k);
// Read only an object's own fields, so a "__proto__" key can't sneak values in.
const own = (o, k) => (hasOwn(o, k) && !Array.isArray(o) ? o[k] : undefined);
// A whole number between lo and hi (anything else becomes lo).
function int(v, lo, hi) {
  const n = typeof v === "number" ? Math.round(v) : NaN;
  return Number.isFinite(n) ? Math.min(hi, Math.max(lo, n)) : lo;
}

// ---------------------------------------------------------------- Naadam data

// Lifetime ranks, like the real state titles, earned by total match wins.
const RANKS = [
  { id: "nachin", mn: "Начин", en: "Falcon", min: 1 },
  { id: "khartsaga", mn: "Харцага", en: "Hawk", min: 3 },
  { id: "zaan", mn: "Заан", en: "Elephant", min: 6 },
  { id: "arslan", mn: "Арслан", en: "Lion", min: 10 },
  { id: "avarga", mn: "Аварга", en: "Titan", min: 20 },
];
const latin = { nachin: "Nachin", khartsaga: "Khartsaga", zaan: "Zaan", arslan: "Arslan", avarga: "Avarga" };

function rankOf(wins) {
  const w = int(wins, 0, 1e9);
  let i = -1;
  RANKS.forEach((r, k) => { if (w >= r.min) i = k; });
  const r = RANKS[i];
  const next = RANKS[i + 1];
  return {
    id: r ? r.id : "none",
    level: i + 1, // 0 = no rank yet, 5 = Avarga
    label: r ? `${latin[r.id]} (${r.en})` : "No rank yet",
    mn: r ? r.mn : "",
    next: next ? { label: `${latin[next.id]} (${next.en})`, mn: next.mn, winsNeeded: next.min - w } : null,
  };
}

// The 10 techniques (мэх) of the game, same ids as scripts/mekh.gd.
const MEKH = Object.freeze({
  achikh: { mn: "Ачих", en: "shoulder load throw" },
  seeren_dungui: { mn: "Сээрэн дунгуй", en: "hip roll" },
  degeedekh: { mn: "Дэгээдэх", en: "inside leg hook" },
  takhimdakh: { mn: "Тахимдах", en: "knee-back pick" },
  usgiidukh: { mn: "Өсгийдөх", en: "heel sweep" },
  guyadakh: { mn: "Гуядах", en: "thigh lift" },
  mushgikh: { mn: "Мушгих", en: "twist down" },
  tongorokh: { mn: "Тонгорох", en: "lift and flip back" },
  khul_avakh: { mn: "Хөл авах", en: "leg grab dive" },
  khariult: { mn: "Хариулт", en: "counter" },
});
const FALLS = ["knee", "elbow", "back"];

// ---------------------------------------------------------------- text cleaning

// Invisible characters: control codes, soft hyphen, zero-width, direction
// tricks (RTL override), word joiners, BOM, variation selectors, Hangul
// fillers, tag characters. Written with \u escapes so this file has no
// hidden characters in it.
const INVISIBLE = /[\u0000-\u001f\u007f-\u009f\u00ad\u034f\u061c\u115f\u1160\u17b4\u17b5\u180b-\u180f\u200b-\u200f\u202a-\u202e\u2060-\u206f\u3164\ufe00-\ufe0f\ufeff\uffa0\ufff0-\ufffb]|\udb40[\udc00-\udfff]/g;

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

// Rate limits per visitor and minute: titles 10, matches 20 (a match takes
// at least half a minute, so 20 covers a whole classroom on one school IP).
// The IP comes from Vercel's own header, which Vercel sets itself (clients
// can't fake it). A client's own X-Forwarded-For is never trusted.
function visitorIp(req) {
  const ip = req.headers["x-vercel-forwarded-for"] || req.headers["x-real-ip"] ||
    (req.socket && req.socket.remoteAddress) || "unknown";
  return String(ip).split(",")[0].trim().slice(0, 64);
}
async function tooMany(d, req, bucket, limit) {
  const minute = Math.floor(Date.now() / 60000);
  const r = await d.collection("rate").findOneAndUpdate(
    { _id: visitorIp(req) + ":" + bucket + ":" + minute },
    { $inc: { n: 1 }, $setOnInsert: { at: new Date() } },
    { upsert: true, returnDocument: "after" }
  );
  const doc = r && r.value !== undefined ? r.value : r; // driver v5 vs v6
  return !!doc && doc.n > limit;
}
const docOf = (r) => (r && r.value !== undefined ? r.value : r); // driver v5 vs v6

// What the outside world sees of a champion.
function publicChampion(c) {
  if (!c) return null;
  const { _id, key, mekhWins, ...rest } = c;
  rest.wins = int(rest.wins, 0, 1e9);
  rest.losses = int(rest.losses, 0, 1e9);
  rest.rank = rankOf(rest.wins);
  rest.favouriteMekh = favouriteMekh(mekhWins);
  return rest;
}

// The technique a champion wins with most.
function favouriteMekh(counts) {
  let best = null;
  for (const id of Object.keys(MEKH)) {
    const n = int(own(counts, id), 0, 1e9);
    if (n > 0 && (!best || n > best.count)) best = { id, ...MEKH[id], count: n };
  }
  return best;
}

// ---------------------------------------------------------------- read routes

app.get("/api/health", async (req, res) => {
  try {
    const d = await db();
    await d.command({ ping: 1 });
    const champions = await d.collection("champions").countDocuments({ wins: { $gte: 1 } });
    const matches = await d.collection("matches").countDocuments({});
    res.json({ ok: true, database: "connected", champions, matches });
  } catch (e) {
    console.error(e);
    res.status(500).json({ ok: false, database: "not connected" });
  }
});

const queryEvent = (req) => (typeof req.query.event === "string" && EVENTS.includes(req.query.event) ? req.query.event : null);
function queryLimit(req, def, max) {
  const n = parseInt(String(req.query.limit), 10);
  return Math.max(1, Math.min(Number.isFinite(n) ? n : def, max));
}

app.get("/api/titles", async (req, res) => {
  try {
    const ev = queryEvent(req);
    const filter = { wins: { $gte: 1 } }; // players who only lost are not in the Hall
    if (ev) filter.events = ev;
    const list = await (await db()).collection("champions")
      .find(filter, { projection: { _id: 0, key: 0 } })
      .sort({ wins: -1, updatedAt: -1 })
      .limit(queryLimit(req, 30, 100))
      .toArray();
    res.json(list.map(publicChampion));
  } catch (e) {
    fail(res, e);
  }
});

app.get("/api/titles/:name", async (req, res) => {
  try {
    const key = keyOf(req.params.name);
    if (!key) return res.status(400).json({ error: "Name is needed" });
    const one = await (await db()).collection("champions").findOne({ key }, { projection: { _id: 0 } });
    if (!one) return res.status(404).json({ error: "No champion with this name yet" });
    res.json(publicChampion(one));
  } catch (e) {
    fail(res, e);
  }
});

// A match as the outside world sees it (no internal keys).
function publicMatch(m) {
  if (!m) return null;
  const { _id, ...rest } = m;
  for (const s of ["winner", "loser"]) {
    if (rest[s] && typeof rest[s] === "object") {
      const { key, ...side } = rest[s];
      rest[s] = side;
    }
  }
  return rest;
}

app.get("/api/matches", async (req, res) => {
  try {
    const ev = queryEvent(req);
    const list = await (await db()).collection("matches")
      .find(ev ? { event: ev } : {}, { projection: { _id: 0 } })
      .sort({ at: -1 })
      .limit(queryLimit(req, 10, 50))
      .toArray();
    res.json(list.map(publicMatch));
  } catch (e) {
    fail(res, e);
  }
});

app.get("/api/champions/:name", async (req, res) => {
  try {
    const key = keyOf(req.params.name);
    if (!key) return res.status(400).json({ error: "Name is needed" });
    const d = await db();
    const one = await d.collection("champions").findOne({ key }, { projection: { _id: 0 } });
    if (!one) return res.status(404).json({ error: "No champion with this name yet" });
    const recent = await d.collection("matches")
      .find({ $or: [{ "winner.key": key }, { "loser.key": key }] }, { projection: { _id: 0 } })
      .sort({ at: -1 })
      .limit(8)
      .toArray();
    const profile = publicChampion(one);
    profile.recent = recent.map((m) => ({ ...publicMatch(m), won: !!m.winner && m.winner.key === key }));
    res.json(profile);
  } catch (e) {
    fail(res, e);
  }
});

// Counters of one event as tidy JSON (missing counters = 0).
function shapeStats(ev, s) {
  s = s || {};
  const n = (v) => int(v, 0, 1e12);
  const out = { event: ev, matches: n(s.matches), updatedAt: s.updatedAt || null };
  if (ev === "bokh") {
    const rounds = n(s.rounds);
    out.rounds = rounds;
    out.falls = Object.fromEntries(FALLS.map((f) => [f, n(own(s.falls, f))]));
    out.mekh = Object.keys(MEKH)
      .map((id) => ({ id, ...MEKH[id], count: n(own(s.mekh, id)) }))
      .sort((a, b) => b.count - a.count);
    out.pushWins = n(s.pushWins); // rounds won without a named technique
    out.palmSaves = n(s.palmSaves);
    out.avgRoundSec = rounds ? Math.round((n(s.roundSec) / rounds) * 10) / 10 : 0;
    out.vsCpu = n(s.vsCpu);
    out.twoPlayer = n(s.twoPlayer);
  } else if (ev === "archery") {
    for (const k of ["shots", "hits", "bonks", "hats"]) out[k] = n(s[k]);
    out.hitRate = out.shots ? Math.round((out.hits / out.shots) * 100) : 0;
  }
  return out;
}

app.get("/api/stats", async (req, res) => {
  try {
    const d = await db();
    const docs = await d.collection("stats").find({}).toArray();
    const byId = Object.fromEntries(docs.filter((x) => EVENTS.includes(x._id)).map((x) => [x._id, x]));
    const champions = await d.collection("champions").countDocuments({ wins: { $gte: 1 } });
    const out = { champions, matches: 0 };
    for (const ev of EVENTS) {
      out[ev] = shapeStats(ev, byId[ev]);
      out.matches += out[ev].matches;
    }
    res.json(out);
  } catch (e) {
    fail(res, e);
  }
});

// ---------------------------------------------------------------- write routes

// Old route (game builds before the match report): one title = one win.
app.post("/api/titles", async (req, res) => {
  const body = req.body && typeof req.body === "object" && !Array.isArray(req.body) ? req.body : {};
  const name = clean(own(body, "name"), 24);
  const title = clean(own(body, "title"), 160);
  const event = EVENTS.includes(own(body, "event")) ? own(body, "event") : "bokh";
  const key = keyOf(name);
  if (!name || !title || !key) return res.status(400).json({ error: "name and title are needed" });
  try {
    const d = await db();
    if (await tooMany(d, req, "t", 10)) return res.status(429).json({ error: "Too many titles. Wait a minute." });
    const now = new Date();
    const result = await d.collection("champions").findOneAndUpdate(
      { key },
      {
        $setOnInsert: { key, name },
        $set: { updatedAt: now, lastTitle: title },
        $min: { firstWin: now },
        $inc: { wins: 1 },
        $addToSet: { events: event },
        // newest first, keep the last 20 titles
        $push: { titles: { $each: [{ title, event, at: now }], $position: 0, $slice: 20 } },
      },
      { upsert: true, returnDocument: "after" }
    );
    res.status(201).json(publicChampion(docOf(result)));
  } catch (e) {
    fail(res, e);
  }
});

// Read and check a match report. Returns { match } or { error }.
// Everything is rebuilt from whitelists and clamped numbers: no text from the
// client reaches a field name, and techniques/falls must be real ones.
function parseMatch(body) {
  const event = own(body, "event");
  if (!EVENTS.includes(event)) return { error: "event must be bokh, archery or horse" };
  const mode = own(body, "mode") === "cpu" ? "cpu" : "2p";
  const side = (s) => {
    const name = clean(own(s, "name"), 24);
    return {
      name,
      key: keyOf(name),
      score: int(own(s, "score"), 0, 999),
      cpu: own(s, "cpu") === true,
      palmSaves: int(own(s, "palm_saves"), 0, 99),
      pushes: int(own(s, "pushes"), 0, 999),
    };
  };
  const winner = side(own(body, "winner"));
  const loser = side(own(body, "loser"));
  if (!winner.key || !loser.key) return { error: "winner and loser names are needed" };
  if (winner.score <= loser.score) return { error: "the winner needs more points than the loser" };
  if (winner.cpu && loser.cpu) return { error: "a match needs at least one human" };

  const match = {
    event,
    mode,
    at: new Date(),
    seconds: int(own(body, "seconds"), 0, 3600),
    winner,
    loser,
    title: clean(own(body, "title"), 160) || null,
  };

  if (event === "bokh") {
    if (winner.score > 9) return { error: "a bökh match is won with 3 falls" };
    const raw = own(body, "rounds");
    if (!Array.isArray(raw)) return { error: "rounds are needed" };
    const rounds = raw.slice(0, 20).map((r) => {
      const how = own(r, "how");
      const mekh = own(r, "mekh");
      return {
        winner: own(r, "winner") === "loser" ? "loser" : "winner",
        how: FALLS.includes(how) ? how : null,
        mekh: typeof mekh === "string" && hasOwn(MEKH, mekh) ? mekh : null,
        sec: int(own(r, "sec"), 0, 600),
      };
    });
    const wonBy = (who) => rounds.filter((r) => r.winner === who).length;
    if (rounds.some((r) => !r.how) || wonBy("winner") !== winner.score || wonBy("loser") !== loser.score) {
      return { error: "rounds don't match the score" };
    }
    match.rounds = rounds;
  } else if (event === "archery") {
    const a = own(body, "archery");
    const shots = int(own(a, "shots"), 0, 99);
    match.archery = {
      shots,
      hits: Math.min(int(own(a, "hits"), 0, 99), shots),
      bonks: int(own(a, "bonks"), 0, 99),
      hats: int(own(a, "hats"), 0, 99),
    };
  }
  return { match };
}

app.post("/api/matches", async (req, res) => {
  const body = req.body && typeof req.body === "object" && !Array.isArray(req.body) ? req.body : {};
  const { match, error } = parseMatch(body);
  if (error) return res.status(400).json({ error });
  try {
    const d = await db();
    if (await tooMany(d, req, "m", 20)) return res.status(429).json({ error: "Too many matches. Wait a minute." });
    const now = match.at;
    const { winner, loser, event } = match;

    // 1) live stats: add this match to the event's counters
    const inc = { matches: 1, [match.mode === "cpu" ? "vsCpu" : "twoPlayer"]: 1 };
    // each player's winning techniques, for their profile ("favourite мэх")
    const mekhWins = { winner: {}, loser: {} };
    if (match.rounds) {
      inc.rounds = match.rounds.length;
      inc.palmSaves = winner.palmSaves + loser.palmSaves;
      inc.roundSec = match.rounds.reduce((t, r) => t + r.sec, 0);
      for (const r of match.rounds) {
        inc["falls." + r.how] = (inc["falls." + r.how] || 0) + 1;
        if (r.mekh) inc["mekh." + r.mekh] = (inc["mekh." + r.mekh] || 0) + 1;
        else inc.pushWins = (inc.pushWins || 0) + 1;
        if (r.mekh) {
          const m = mekhWins[r.winner];
          m["mekhWins." + r.mekh] = (m["mekhWins." + r.mekh] || 0) + 1;
        }
      }
    }
    if (match.archery) Object.assign(inc, match.archery);
    await d.collection("stats").updateOne({ _id: event }, { $inc: inc, $set: { updatedAt: now } }, { upsert: true });

    // 2) the winner's champion page (the computer is never a champion)
    let champion = null;
    if (!winner.cpu) {
      const update = {
        $setOnInsert: { key: winner.key, name: winner.name },
        $set: { updatedAt: now },
        $min: { firstWin: now },
        $inc: { wins: 1, palmSaves: winner.palmSaves, ...mekhWins.winner },
        $addToSet: { events: event },
      };
      if (match.title) {
        update.$set.lastTitle = match.title;
        update.$push = { titles: { $each: [{ title: match.title, event, at: now }], $position: 0, $slice: 20 } };
      }
      const r = await d.collection("champions").findOneAndUpdate({ key: winner.key }, update,
        { upsert: true, returnDocument: "after" });
      champion = publicChampion(docOf(r));
    }
    // 3) the loser's record (losses count too: Bayan Khodood is part of the story)
    if (!loser.cpu) {
      await d.collection("champions").updateOne(
        { key: loser.key },
        {
          $setOnInsert: { key: loser.key, name: loser.name, wins: 0 },
          $set: { updatedAt: now },
          $inc: { losses: 1, palmSaves: loser.palmSaves, ...mekhWins.loser },
          $addToSet: { events: event },
        },
        { upsert: true }
      );
    }
    // 4) the match itself, for the feed and the profiles
    await d.collection("matches").insertOne({ ...match });
    res.status(201).json({ ok: true, match: publicMatch(match), champion });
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
module.exports.rankOf = rankOf;
module.exports.parseMatch = parseMatch;

// Local run: node api/index.js
if (require.main === module) {
  const port = process.env.PORT || 3000;
  app.listen(port, () => console.log(`Naadam Chaos API on http://localhost:${port}`));
}
