import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { after, before, test } from "node:test";

const folder = fs.mkdtempSync(path.join(os.tmpdir(), "wait-family-"));
process.env.TURSO_DATABASE_URL = `file:${path.join(folder, "test.db")}`;
delete process.env.TURSO_AUTH_TOKEN;

const { default: client, get, run } = await import("../src/db.js");
const { default: app } = await import("../src/app.js");

let server;
let nextVisitor = 1;
const newVisitor = () => `10.0.0.${nextVisitor++}`;

const post = async (url, body, visitor = newVisitor()) => {
  const response = await fetch(`http://localhost:${server.address().port}${url}`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Real-IP": visitor },
    body: JSON.stringify(body),
  });
  return { status: response.status, headers: response.headers, body: await response.json() };
};

const recipe = (title, extra = {}) => ({
  title,
  description: "A test",
  ingredients: ["1 egg"],
  steps: ["Boil it"],
  ...extra,
});

const approvedRecipe = async () => {
  const { body } = await post("/api/recipes", recipe(`Approved ${nextVisitor}`));
  await run("UPDATE recipes SET status = 'approved' WHERE id = @id", { id: body.recipeId });
  return body.recipeId;
};

const count = async (table) => Number((await get(`SELECT COUNT(*) AS total FROM ${table}`)).total);

before(async () => {
  await client.executeMultiple(fs.readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
  server = app.listen(0);
  await new Promise((resolve) => server.once("listening", resolve));
});

after(() => {
  server.close();
  client.close();
  fs.rmSync(folder, { recursive: true, force: true });
});

test("a recipe sent twice is kept once", async () => {
  const first = await post("/api/recipes", recipe("Pie"));
  const second = await post("/api/recipes", recipe("Pie"));
  assert.equal(first.status, 201);
  assert.equal(second.status, 201);
  assert.equal(second.body.recipeId, first.body.recipeId);

  const changed = await post("/api/recipes", recipe("Pie", { steps: ["Bake it"] }));
  assert.notEqual(changed.body.recipeId, first.body.recipeId);
});

test("oversized recipes are turned down with a reason", async () => {
  const cases = [
    { title: "x".repeat(201) },
    { description: "x".repeat(5001) },
    { submittedBy: "x".repeat(101) },
    { ingredients: Array(201).fill("1 egg") },
    { steps: ["x".repeat(2001)] },
  ];
  for (const extra of cases) {
    const result = await post("/api/recipes", recipe("Too long", extra));
    assert.equal(result.status, 400);
    assert.match(result.body.message, /characters or fewer|up to 200 lines/);
  }
});

test("one visitor can send 30 recipes an hour, and others aren't affected", async () => {
  const visitor = newVisitor();
  for (let i = 0; i < 30; i += 1) {
    assert.equal((await post("/api/recipes", recipe("Same soup"), visitor)).status, 201);
  }
  const blocked = await post("/api/recipes", recipe("Same soup"), visitor);
  assert.equal(blocked.status, 429);
  assert.ok(Number(blocked.headers.get("retry-after")) > 0);
  assert.equal((await post("/api/recipes", recipe("Same soup"))).status, 201);
});

test("a retried I made this counts once, even while the first is still running", async () => {
  const id = await approvedRecipe();
  const visitor = newVisitor();
  const url = `/api/recipes/${id}/made-this`;
  const results = await Promise.all([post(url, {}, visitor), post(url, {}, visitor)]);
  assert.deepEqual(results.map((result) => [result.status, result.body.likes]), [[201, 1], [201, 1]]);
  assert.equal((await post(url, {})).body.likes, 2);
});

test("a retried note is kept once when another server instance gets the retry", async () => {
  const id = await approvedRecipe();
  const url = `/api/recipes/${id}/made-this`;
  const before = await count("made_this");
  const note = { name: "Gran", note: "Lovely" };
  const first = await post(url, note);
  const second = await post(url, note);
  assert.deepEqual(first.body, { likes: 1, notePending: true });
  assert.deepEqual(second.body, first.body);
  assert.equal(await count("made_this"), before + 1);
});

test("a missing recipe is still a 404", async () => {
  assert.equal((await post("/api/recipes/99999/made-this", {})).status, 404);
});

test("the daily caps stop a flood from many addresses", async () => {
  const id = await approvedRecipe();
  await run(`WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 200)
             INSERT INTO made_this (recipe_id, note) SELECT @id, 'spam ' || i FROM n`, { id });
  const url = `/api/recipes/${id}/made-this`;
  assert.equal((await post(url, { note: "One more" })).status, 429);
  assert.equal((await post(url, {})).body.likes, 1);

  await run(`WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 100)
             INSERT INTO recipes (title, description, ingredients, steps) SELECT 'spam ' || i, '-', '[]', '[]' FROM n`);
  assert.equal((await post("/api/recipes", recipe("One more"))).status, 429);
});
