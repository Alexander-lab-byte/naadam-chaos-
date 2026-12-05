// Hall of Titles API security tests. Run: node tests/api_test.js  -> prints API OK
// Uses a small fake database (no MongoDB needed).
const assert = require("assert");
const http = require("http");
const app = require("../api/index.js");
const { clean, keyOf } = app;

// --- fake MongoDB: only what the API uses ---
function fakeDb() {
  const cols = {};
  const col = (name) => (cols[name] ||= {
    docs: [],
    async findOneAndUpdate(q, u) {
      const k = Object.keys(q)[0];
      let d = this.docs.find((x) => x[k] === q[k]);
      if (!d) { d = { [k]: q[k], ...(u.$setOnInsert || {}) }; this.docs.push(d); }
      Object.assign(d, u.$set || {});
      for (const [f, n] of Object.entries(u.$inc || {})) d[f] = (d[f] || 0) + n;
      for (const [f, v] of Object.entries(u.$addToSet || {})) { d[f] ||= []; if (!d[f].includes(v)) d[f].push(v); }
      for (const [f, v] of Object.entries(u.$push || {})) { d[f] = [...v.$each, ...(d[f] || [])].slice(0, v.$slice); }
      return { ...d };
    },
    async findOne(q) { return this.docs.find((x) => x.key === q.key) || null; },
    find() { const docs = this.docs; return { sort() { return this; }, limit() { return this; }, toArray: async () => docs }; },
    async countDocuments() { return this.docs.length; },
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
  r = await req(port, "POST", "/api/titles", { name: "B", title: "x".repeat(5000) });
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

  server.close();
  console.log("API OK");
})().catch((e) => { console.error("FAIL:", e.message); process.exit(1); });
