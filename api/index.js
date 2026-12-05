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

const express = require("express");
const { MongoClient } = require("mongodb");

const app = express();
app.use(express.json({ limit: "10kb" }));

// Allow the game (also when run from the Godot editor) to call the API.
app.use((req, res, next) => {
  res.setHeader("Access-Control-Allow-Origin", "*");
  res.setHeader("Access-Control-Allow-Methods", "GET,POST,OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type");
  if (req.method === "OPTIONS") return res.sendStatus(204);
  next();
});

// Reuse one connection between requests (important on serverless).
let clientPromise = null;
async function db() {
  const uri = process.env.MONGODB_URI;
  if (!uri) throw new Error("MONGODB_URI is not set");
  if (!clientPromise) {
    clientPromise = new MongoClient(uri, { serverSelectionTimeoutMS: 6000 }).connect();
    clientPromise.catch(() => { clientPromise = null; });
  }
  const client = await clientPromise;
  return client.db(process.env.MONGODB_DB || "naadam_chaos");
}

const EVENTS = ["bokh", "archery", "horse"];
const clean = (s, max) => String(s || "").replace(/[<>]/g, "").trim().slice(0, max);

app.get("/api/health", async (req, res) => {
  try {
    const d = await db();
    await d.command({ ping: 1 });
    const champions = await d.collection("champions").countDocuments();
    res.json({ ok: true, database: "connected", champions });
  } catch (e) {
    res.status(500).json({ ok: false, database: "not connected", error: e.message });
  }
});

app.get("/api/titles", async (req, res) => {
  try {
    const limit = Math.min(parseInt(req.query.limit) || 30, 100);
    const filter = EVENTS.includes(req.query.event) ? { events: req.query.event } : {};
    const list = await (await db()).collection("champions")
      .find(filter, { projection: { _id: 0, key: 0 } })
      .sort({ wins: -1, updatedAt: -1 })
      .limit(limit)
      .toArray();
    res.json(list);
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

app.get("/api/titles/:name", async (req, res) => {
  try {
    const key = clean(req.params.name, 24).toLowerCase();
    const one = await (await db()).collection("champions")
      .findOne({ key }, { projection: { _id: 0, key: 0 } });
    if (!one) return res.status(404).json({ error: "No champion with this name yet" });
    res.json(one);
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

app.post("/api/titles", async (req, res) => {
  const name = clean(req.body.name, 24);
  const title = clean(req.body.title, 160);
  const event = EVENTS.includes(req.body.event) ? req.body.event : "bokh";
  if (!name || !title) return res.status(400).json({ error: "name and title are needed" });
  try {
    const now = new Date();
    const result = await (await db()).collection("champions").findOneAndUpdate(
      { key: name.toLowerCase() },
      {
        $setOnInsert: { key: name.toLowerCase(), name, firstWin: now },
        $set: { updatedAt: now, lastTitle: title },
        $inc: { wins: 1 },
        $addToSet: { events: event },
        // newest first, keep the last 20 titles
        $push: { titles: { $each: [{ title, event, at: now }], $position: 0, $slice: 20 } },
      },
      { upsert: true, returnDocument: "after", projection: { _id: 0, key: 0 } }
    );
    res.status(201).json(result.value || result);
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

module.exports = app;

// Local run: node api/index.js
if (require.main === module) {
  const port = process.env.PORT || 3000;
  app.listen(port, () => console.log(`Hall of Titles API on http://localhost:${port}`));
}
