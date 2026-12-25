import { all, get, run } from "../db.js";

export const MADE_THIS_STATUSES = ["pending", "approved", "rejected"];

const NAME_MAX = 60;
const NOTE_MAX = 600;
const MAX_NOTES_PER_DAY = 200;

const mapNote = (row) => ({
  id: row.id,
  recipeId: row.recipe_id,
  recipeTitle: row.recipe_title,
  name: row.name,
  note: row.note,
  status: row.status,
  createdAt: row.created_at,
});

const clip = (value, max) => {
  const text = String(value ?? "").replace(/\s+/g, " ").trim();
  return text ? text.slice(0, max) : null;
};

export const listApprovedNotes = async (recipeId) =>
  (
    await all(
      `SELECT id, recipe_id, name, note, status, created_at
       FROM made_this
       WHERE recipe_id = @recipeId AND status = 'approved'
       ORDER BY datetime(created_at) DESC`,
      { recipeId }
    )
  ).map(mapNote);

const likesOf = async (recipeId) =>
  (await get(`SELECT likes FROM recipes WHERE id = @id`, { id: recipeId })).likes;

// Every "I made this" bumps the public counter right away; a name or note
// becomes a story that waits for admin approval. The same name and note again
// within two minutes is a retry after a dropped connection, not a second batch.
export const recordMadeThis = async (recipeId, { name, note }) => {
  const recipe = await get(`SELECT id, status FROM recipes WHERE id = @id`, { id: recipeId });
  if (!recipe || recipe.status !== "approved") {
    return null;
  }

  const cleanName = clip(name, NAME_MAX);
  const cleanNote = clip(note, NOTE_MAX);
  const notePending = Boolean(cleanName || cleanNote);
  if (notePending) {
    const details = { recipeId, name: cleanName, note: cleanNote };
    const repeat = await get(
      `SELECT id FROM made_this
       WHERE recipe_id = @recipeId AND name IS @name AND note IS @note
         AND datetime(created_at) > datetime('now', '-2 minutes')`,
      details
    );
    if (repeat) {
      return { likes: await likesOf(recipeId), notePending };
    }
    const today = await get(
      `SELECT COUNT(*) AS total FROM made_this
       WHERE status = 'pending' AND datetime(created_at) > datetime('now', '-1 day')`
    );
    if (Number(today.total) >= MAX_NOTES_PER_DAY) {
      return { full: true };
    }
    await run(`INSERT INTO made_this (recipe_id, name, note) VALUES (@recipeId, @name, @note)`, details);
  }

  await run(`UPDATE recipes SET likes = likes + 1 WHERE id = @id`, { id: recipeId });
  return { likes: await likesOf(recipeId), notePending };
};

export const listNotesForAdmin = async (status) =>
  (
    await all(
      `SELECT m.id, m.recipe_id, r.title AS recipe_title, m.name, m.note, m.status, m.created_at
       FROM made_this m
       JOIN recipes r ON r.id = m.recipe_id
       ${status ? "WHERE m.status = @status" : ""}
       ORDER BY datetime(m.created_at) DESC`,
      status ? { status } : {}
    )
  ).map(mapNote);

export const setNoteStatus = async (id, status) =>
  (await run(`UPDATE made_this SET status = @status WHERE id = @id`, { id, status })).rowsAffected;

export const deleteNote = async (id) =>
  (await run(`DELETE FROM made_this WHERE id = @id`, { id })).rowsAffected;
