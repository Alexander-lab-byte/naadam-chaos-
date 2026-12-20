// Hall of Titles API security tests. Run: node tests/api_test.js  -> prints API OK
// Uses a small fake database (no MongoDB needed).
const assert = require("assert");
const http = require("http");
const app = require("../api/index.js");
const { clean, keyOf } = app;

// --- fake MongoDB: only what the API uses ---
// get/set by dotted path ("falls.knee")
const getP = (o, p) => p.split(".").reduce((x, k) => (x == null ? undefined : x[k]), o);
function setP(o, p, v) { const ks = p.split("."); let x = o; for (const k of ks.slice(0, -1)) x = x[k] ||= {}; x[ks.at(-1)] = v; }
function matches(doc, q) {
  return Object.entries(q || {}).every(([k, v]) => {
    if (k === "$or") return v.some((sub) => matches(doc, sub));
    const have = getP(doc, k);
    if (v && typeof v === "object" && !(v instanceof Date) && "$gte" in v) return (have || 0) >= v.$gte;
    if (Array.isArray(have)) return have.includes(v);
    return have === v;
  });
}
function applyUpdate(d, u, inserted) {
  if (inserted) for (const [f, v] of Object.entries(u.$setOnInsert || {})) setP(d, f, v);
  for (const [f, v] of Object.entries(u.$set || {})) setP(d, f, v);
  for (const [f, v] of Object.entries(u.$min || {})) { const h = getP(d, f); if (h === undefined || v < h) setP(d, f, v); }
  for (const [f, n] of Object.entries(u.$inc || {})) setP(d, f, (getP(d, f) || 0) + n);
  for (const [f, v] of Object.entries(u.$addToSet || {})) { const a = getP(d, f) || []; if (!a.includes(v)) a.push(v); setP(d, f, a); }
  for (const [f, v] of Object.entries(u.$push || {})) setP(d, f, [...v.$each, ...(getP(d, f) || [])].slice(0, v.$slice));
}
function fakeDb() {
  const cols = {};
  const col = (name) => (cols[name] ||= {
    docs: [],
    upsert(q, u) {
      let d = this.docs.find((x) => matches(x, q));
      const inserted = !d;
      if (inserted) { d = { ...q }; this.docs.push(d); }
      applyUpdate(d, u, inserted);
      return d;
    },
    async findOneAndUpdate(q, u) { return JSON.parse(JSON.stringify(this.upsert(q, u))); },
    async updateOne(q, u) { this.upsert(q, u); return { acknowledged: true }; },
    async insertOne(doc) { doc._id = "id" + this.docs.length; this.docs.push(JSON.parse(JSON.stringify(doc))); return { insertedId: doc._id }; },
    async findOne(q) { return this.docs.find((x) => matches(x, q)) || null; },
    find(q) {
      let docs = this.docs.filter((x) => matches(x, q));
      return {
        sort(spec) { const [[f, dir]] = Object.entries(spec); docs = [...docs].sort((a, b) => ((getP(a, f) > getP(b, f) ? 1 : getP(a, f) < getP(b, f) ? -1 : 0) * dir)); return this; },
        limit(n) { docs = docs.slice(0, n); return this; },
        toArray: async () => JSON.parse(JSON.stringify(docs)),
      };
    },
    async countDocuments(q) { return this.docs.filter((x) => matches(x, q)).length; },
  });
  return { collection: col, command: async () => ({ ok: 1 }), cols };
}

function req(port, method, path, body, headers = {}) {
  return new Promise((resolve, reject) => {
    const data = typeof body === "string" ? body : body ? JSON.stringify(body) : null;
    const r = http.request({ port, method, path, headers: { "Content-Type": "application/json", ...headers } }, (res) => {
      let s = ""; res.on("data", (c) => (s += c));
      res.on("end", () => { let j = null; try { j = JSON.parse(s); } catch {} resolve({ status: res.statusCode, body: j, headers: res.headers }); });
    });
    r.on("error", reject);
    if (data) r.write(data);
    r.end();
  });
}

(async () => {
  // --- clean / keyOf (item 2: long names, item 20: Unicode) ---
  assert.strictEqual(clean("A".repeat(60), 24).length, 24, "52-char name is cut to 24");
  assert.strictEqual(keyOf("ＡＮＡＲ"), "anar", "full-width letters = normal letters");
  assert.strictEqual(keyOf("An​ar"), "anar", "zero-width space removed");
  assert.strictEqual(keyOf("‮Anar"), "anar", "right-to-left override removed");
  assert.strictEqual(keyOf("Anár"), keyOf("Anár"), "accents: two forms, one key");
  assert.strictEqual(keyOf("Анар"), "анар", "Cyrillic (Mongolian) names still work");
  assert.strictEqual(clean("<b>x</b>", 24), "bx/b", "no HTML brackets");
  assert.strictEqual(clean({ $gt: "" }, 24), "", "objects are not names (NoSQL injection)");
  assert.strictEqual(clean(["a"], 24), "", "arrays are not names");
  assert.strictEqual(Array.from(clean("🏆".repeat(30), 24)).length, 24, "emoji are not cut in half");
  // ReDoS: a huge weird string must clean fast
  let t = Date.now(); clean(" \t".repeat(200000) + "x", 24); assert(Date.now() - t < 200, "clean is fast");

  // --- HTTP ---
  const db = fakeDb();
  app.locals.testDb = db;
  const server = app.listen(0);
  const port = server.address().port;

  let r = await req(port, "POST", "/api/titles", { name: "Anar", title: "Nachin, the Mighty One" });
  assert.strictEqual(r.status, 201);
  assert.strictEqual(r.headers["cache-control"], "no-store", "no caching (item 10)");
  assert(!r.headers["x-powered-by"], "no x-powered-by");
  r = await req(port, "POST", "/api/titles", { name: "ＡＮ​ＡＲ", title: "again" });
  assert.strictEqual(r.body.wins, 2, "Unicode look-alike name counts as the same champion");
  assert.strictEqual(db.cols.champions.docs.length, 1);

  r = await req(port, "POST", "/api/titles", '{"name": "x", "title": ');
  assert.strictEqual(r.status, 400, "bad JSON -> 400");
  assert(!JSON.stringify(r.body).includes("at "), "no stack trace");
  r = await req(port, "POST", "/api/titles", { name: { $ne: null }, title: "x" });
  assert.strictEqual(r.status, 400, "object name rejected");
  r = await req(port, "POST", "/api/titles", '{"__proto__": {"name": "Hacker", "title": "pwned"}}');
  assert.strictEqual(r.status, 400, "prototype pollution gives no name (item 16)");
  assert.strictEqual({}.title, undefined, "Object prototype is clean");
  r = await req(port, "POST", "/api/titles", { name: "B", title: "x".repeat(9000) });
  assert.strictEqual(r.status, 413, "big body rejected");
  r = await req(port, "POST", "/api/titles", { name: "​​", title: "x" });
  assert.strictEqual(r.status, 400, "invisible-only name rejected");

  // Rate limit (item 11: spoofed X-Forwarded-For must not give a fresh quota)
  let last;
  for (let i = 0; i < 12; i++) {
    last = await req(port, "POST", "/api/titles", { name: "Spam", title: "t" + i },
      { "X-Forwarded-For": "1.2.3." + i, "X-Vercel-Forwarded-For": "9.9.9.9" });
  }
  assert.strictEqual(last.status, 429, "11th POST in a minute from one visitor is blocked");
  r = await req(port, "POST", "/api/titles", { name: "Other", title: "t" }, { "X-Vercel-Forwarded-For": "8.8.8.8" });
  assert.strictEqual(r.status, 201, "another visitor is not blocked");

  // Errors don't leak database details
  app.locals.testDb = { collection() { throw new Error("mongodb+srv://secret@cluster"); }, command() { throw new Error("secret"); } };
  r = await req(port, "GET", "/api/titles");
  assert.strictEqual(r.status, 500);
  assert(!JSON.stringify(r.body).includes("secret"), "no database details in errors");
  r = await req(port, "GET", "/api/health");
  assert(!JSON.stringify(r.body).includes("secret"), "health hides details");
  app.locals.testDb = db;

  r = await req(port, "GET", "/api/titles?limit[]=5&event[$ne]=x");
  assert.strictEqual(r.status, 200, "weird query params are ignored");
  r = await req(port, "GET", "/api/titles/%EF%BC%A1%EF%BC%AE%EF%BC%A1%EF%BC%B2");
  assert.strictEqual(r.status, 200, "full-width lookup finds Anar");


  // ---------------------------------------------------------------- v2: matches, ranks, stats, profiles
  const { rankOf, parseMatch } = app;
  assert.strictEqual(rankOf(0).id, "none");
  assert.strictEqual(rankOf(1).label, "Nachin (Falcon)");
  assert.strictEqual(rankOf(2).next.winsNeeded, 1, "2 wins: 1 more to Khartsaga");
  assert.strictEqual(rankOf(6).id, "zaan");
  assert.strictEqual(rankOf(25).id, "avarga");
  assert.strictEqual(rankOf(25).next, null, "Avarga is the top");
  assert.strictEqual(rankOf("9999").id, "none", "strings are not wins");

  const match = (o = {}) => ({
    event: "bokh", mode: "2p", seconds: 61, title: "Arslan (Lion), Leg-Thief",
    winner: { name: "Temuulen", score: 3, palm_saves: 1, pushes: 4 },
    loser: { name: "Gunjid", score: 1, palm_saves: 2, pushes: 2 },
    rounds: [
      { winner: "winner", how: "back", mekh: "khul_avakh", sec: 12 },
      { winner: "loser", how: "knee", mekh: "mushgikh", sec: 20 },
      { winner: "winner", how: "elbow", mekh: "", sec: 9 },
      { winner: "winner", how: "back", mekh: "khul_avakh", sec: 14 },
    ],
    ...o,
  });

  // checks on the report itself
  assert(parseMatch(match()).match, "a good report passes");
  assert(parseMatch(match({ event: "chess" })).error, "unknown event");
  assert(parseMatch(match({ winner: { name: "A", score: 1 }, loser: { name: "B", score: 1 } })).error, "a draw is not a win");
  assert(parseMatch(match({ rounds: match().rounds.slice(0, 2) })).error, "rounds must match the score");
  assert(parseMatch(match({ rounds: [{ winner: "winner", how: "nose", sec: 1 }, ...match().rounds.slice(1)] })).error, "only knee/elbow/back");
  assert(parseMatch(match({ winner: { name: "CPU", score: 3, cpu: true }, loser: { name: "CPU", score: 1, cpu: true } })).error, "CPU vs CPU is not saved");
  const sneaky = parseMatch(match({ rounds: match().rounds.map((r, i) => (i === 0 ? { ...r, mekh: "constructor" } : r)) }));
  assert.strictEqual(sneaky.match.rounds[0].mekh, null, "only real techniques (no prototype names)");
  const dollar = parseMatch(match({ rounds: match().rounds.map((r, i) => (i === 0 ? { ...r, mekh: "$where" } : r)) }));
  assert.strictEqual(dollar.match.rounds[0].mekh, null, "no $ operators sneak into counter names");

  db.cols.rate && (db.cols.rate.docs = []); // fresh rate limits
  r = await req(port, "POST", "/api/matches", match(), { "X-Vercel-Forwarded-For": "7.7.7.7" });
  assert.strictEqual(r.status, 201, JSON.stringify(r.body));
  assert.strictEqual(r.body.champion.name, "Temuulen");
  assert.strictEqual(r.body.champion.wins, 1);
  assert.strictEqual(r.body.champion.rank.label, "Nachin (Falcon)");
  assert.strictEqual(r.body.champion.favouriteMekh.id, "khul_avakh");
  assert(!("key" in r.body.match.winner), "internal keys stay inside");
  assert.strictEqual(db.cols.matches.docs.length, 1);

  // two more wins: Khartsaga (Hawk)
  for (let i = 0; i < 2; i++) await req(port, "POST", "/api/matches", match(), { "X-Vercel-Forwarded-For": "7.7.7.7" });
  r = await req(port, "GET", "/api/champions/TEMUULEN");
  assert.strictEqual(r.status, 200);
  assert.strictEqual(r.body.wins, 3);
  assert.strictEqual(r.body.losses, 0);
  assert.strictEqual(r.body.rank.label, "Khartsaga (Hawk)");
  assert.strictEqual(r.body.recent.length, 3);
  assert.strictEqual(r.body.recent[0].won, true);
  assert.strictEqual(r.body.titles[0].title, "Arslan (Lion), Leg-Thief");

  // the loser has a record, but is not in the Hall list
  r = await req(port, "GET", "/api/champions/gunjid");
  assert.strictEqual(r.body.wins, 0);
  assert.strictEqual(r.body.losses, 3);
  assert.strictEqual(r.body.favouriteMekh.id, "mushgikh", "the loser's own winning round counts for him");
  assert.strictEqual(r.body.recent[0].won, false);
  r = await req(port, "GET", "/api/titles");
  assert(!r.body.some((c) => c.name === "Gunjid"), "0-win players are not in the Hall");
  assert(r.body.every((c) => c.rank && c.rank.label), "every champion has a rank");

  // CPU wins: stats yes, champion no
  r = await req(port, "POST", "/api/matches", match({ mode: "cpu", winner: { name: "CPU", score: 3, cpu: true }, loser: { name: "Enkhbold", score: 0 },
    rounds: [1, 2, 3].map(() => ({ winner: "winner", how: "back", mekh: "achikh", sec: 10 })) }), { "X-Vercel-Forwarded-For": "7.7.7.7" });
  assert.strictEqual(r.status, 201, JSON.stringify(r.body));
  assert.strictEqual(r.body.champion, null, "the computer is never a champion");
  r = await req(port, "GET", "/api/titles/cpu");
  assert.strictEqual(r.status, 404);

  // live stats
  r = await req(port, "GET", "/api/stats");
  assert.strictEqual(r.status, 200);
  const b = r.body.bokh;
  assert.strictEqual(b.matches, 4);
  assert.strictEqual(b.rounds, 15);
  assert.deepStrictEqual(b.falls, { knee: 3, elbow: 3, back: 9 });
  assert.strictEqual(b.mekh[0].id, "khul_avakh", "most used technique first");
  assert.strictEqual(b.mekh[0].count, 6);
  assert.strictEqual(b.mekh.length, 10, "all 10 techniques are listed");
  assert.strictEqual(b.pushWins, 3);
  assert.strictEqual(b.vsCpu, 1);
  assert.strictEqual(b.twoPlayer, 3);
  assert.strictEqual(b.avgRoundSec, Math.round(((12 + 20 + 9 + 14) * 3 + 30) / 15 * 10) / 10);
  assert.strictEqual(r.body.archery.matches, 0);

  // archery report
  r = await req(port, "POST", "/api/matches", { event: "archery", mode: "cpu", title: "Mergen",
    winner: { name: "Munkhjin", score: 54 }, loser: { name: "CPU", score: 31, cpu: true },
    archery: { shots: 4, hits: 9, bonks: 1, hats: 0 } }, { "X-Vercel-Forwarded-For": "7.7.7.7" });
  assert.strictEqual(r.status, 201, JSON.stringify(r.body));
  r = await req(port, "GET", "/api/stats");
  assert.strictEqual(r.body.archery.hits, 4, "hits can't be more than shots");
  assert.strictEqual(r.body.archery.hitRate, 100);

  // match feed
  r = await req(port, "GET", "/api/matches?limit=2");
  assert.strictEqual(r.body.length, 2);
  assert.strictEqual(r.body[0].event, "archery", "newest first");
  r = await req(port, "GET", "/api/matches?event=bokh&limit=50");
  assert.strictEqual(r.body.length, 4);
  r = await req(port, "GET", "/api/health");
  assert.strictEqual(r.body.matches, 5);

  // bad reports are refused before the database
  r = await req(port, "POST", "/api/matches", { event: "bokh", winner: { name: { $ne: 1 }, score: 3 }, loser: { name: "x" } });
  assert.strictEqual(r.status, 400);
  r = await req(port, "POST", "/api/matches", '{"__proto__": {"event": "bokh"}}');
  assert.strictEqual(r.status, 400);
  // match rate limit: 20 a minute
  for (let i = 0; i < 18; i++) last = await req(port, "POST", "/api/matches", match(), { "X-Vercel-Forwarded-For": "6.6.6.6" });
  assert.strictEqual(last.status, 201);
  for (let i = 0; i < 3; i++) last = await req(port, "POST", "/api/matches", match(), { "X-Vercel-Forwarded-For": "6.6.6.6" });
  assert.strictEqual(last.status, 429, "21st match in a minute is blocked");

  // ---------------------------------------------------------------- browser origins (no cross-site spam)
  r = await req(port, "POST", "/api/titles", { name: "Evil", title: "t" }, { Origin: "https://evil.example", "X-Vercel-Forwarded-For": "5.5.5.5" });
  assert.strictEqual(r.status, 403, "another website can't post results");
  assert(!r.headers["access-control-allow-origin"], "no CORS for other websites");
  r = await req(port, "GET", "/api/titles", null, { Origin: "https://naadam-chaos.vercel.app" });
  assert.strictEqual(r.headers["access-control-allow-origin"], "https://naadam-chaos.vercel.app", "our site is allowed");
  r = await req(port, "GET", "/api/titles", null, { Origin: "https://naadam-chaos-abc123-acmne1.vercel.app" });
  assert.strictEqual(r.status, 200, "Vercel previews are allowed");
  r = await req(port, "GET", "/api/titles", null, { Origin: "https://naadam-chaos.vercel.app.evil.com" });
  assert(!r.headers["access-control-allow-origin"], "look-alike domains are not allowed");
  r = await req(port, "OPTIONS", "/api/matches", null, { Origin: "https://evil.example" });
  assert.strictEqual(r.status, 403, "preflight from another website is refused");
  r = await req(port, "POST", "/api/titles", { name: "Local", title: "t" }, { "X-Vercel-Forwarded-For": "5.5.5.6" });
  assert.strictEqual(r.status, 201, "no Origin (Godot editor, same-site) still works");
  r = await req(port, "POST", "/api/titles", { name: "Same", title: "t" }, { Origin: "https://naadam.example.mn", Host: "naadam.example.mn", "X-Vercel-Forwarded-For": "5.5.5.7" });
  assert.strictEqual(r.status, 201, "a page on its own custom domain can post");
  let t1 = Date.now(); app.parseMatch({ event: "bokh", winner: { name: "a".repeat(100000) }, loser: { name: "b" } }); assert(Date.now() - t1 < 200, "huge names are cut fast");

  server.close();
  console.log("API OK");
})().catch((e) => { console.error("FAIL:", e.message); process.exit(1); });
