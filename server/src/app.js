import express from "express";
import cors from "cors";
import dotenv from "dotenv";
import crypto from "crypto";
import cookieParser from "cookie-parser";
import { all, run, get } from "./db.js";
import { cleanIngredients, cleanSteps } from "./lib/cleanRecipeLines.js";
import {
  MADE_THIS_STATUSES,
  deleteNote,
  listApprovedNotes,
  listNotesForAdmin,
  recordMadeThis,
  setNoteStatus,
} from "./lib/madeThis.js";
import { renderRecipeSharePage } from "./lib/sharePreview.js";
import { createOnce, limitPerVisitor, visitorOf } from "./lib/spamLimits.js";

dotenv.config();

const allowedOrigins = (
  process.env.CORS_ORIGINS ||
  "http://localhost:3000,http://localhost:5173,https://thewaitfamily.com,https://www.thewaitfamily.com"
)
  .split(",")
  .map((origin) => origin.trim())
  .filter(Boolean);

const app = express();
const ADMIN_USERNAME = process.env.ADMIN_USERNAME;
const ADMIN_PASSWORD = process.env.ADMIN_PASSWORD;
const RECIPE_STATUSES = ["pending", "approved", "rejected"];
const MAX_RECIPE_MINUTES = 3 * 24 * 60;
const RECIPE_CATEGORIES = [
  "breakfast",
  "lunch",
  "dinner",
  "dessert",
  "salad",
  "side",
  "snack",
  "beverage",
  "appetizer",
  "other",
];
const HOUR = 60 * 60 * 1000;
const MAX_RECIPES_PER_DAY = 100;
const MAX_RECIPE_LINES = 200;
const MAX_LINE_LENGTH = 2000;
const RECIPE_TEXT_LIMITS = [
  ["title", "Title", 200],
  ["description", "Description", 5000],
  ["submittedBy", "Your name", 100],
];
const BUSY_MESSAGE = "We've had a lot sent in lately. Please try again later.";
const BLOG_FEED_URL =
  process.env.BLOG_FEED_URL ||
  "https://phxwaitroom.blogspot.com/feeds/posts/default?alt=json";
// Blogger returns at most this many posts per request, whatever is asked for.
const BLOG_PAGE_SIZE = 150;
const BLOG_CACHE_TTL = Number(process.env.BLOG_CACHE_TTL || 15 * 60 * 1000);
const MONTH_NAMES = [
  "January",
  "February",
  "March",
  "April",
  "May",
  "June",
  "July",
  "August",
  "September",
  "October",
  "November",
  "December",
];
const SESSION_SECRET = process.env.ADMIN_SESSION_SECRET || ADMIN_PASSWORD || "";
const SESSION_MAX_AGE = 30 * 24 * 60 * 60 * 1000;
let blogCache = { timestamp: 0, payload: null };

const decodeHtmlEntities = (text = "") =>
  text
    .replace(/&#(\d+);/g, (_, dec) => String.fromCharCode(Number(dec)))
    .replace(/&#x([0-9a-f]+);/gi, (_, hex) =>
      String.fromCharCode(parseInt(hex, 16))
    )
    .replace(/&nbsp;/gi, " ")
    .replace(/&amp;/gi, "&")
    .replace(/&quot;/gi, '"')
    .replace(/&apos;/gi, "'")
    .replace(/&lt;/gi, "<")
    .replace(/&gt;/gi, ">");

const stripHtml = (html = "") =>
  decodeHtmlEntities(
    html
      .replace(/<br\s*\/?>/gi, "\n")
      .replace(/<\/p>/gi, "\n\n")
      .replace(/<[^>]*>/g, " ")
      .replace(/\s+/g, " ")
      .trim()
  );

const extractFirstImage = (html = "") => {
  const match = html.match(/<img[^>]+src=["']([^"']+)["']/i);
  return match ? match[1] : null;
};

// Blogger thumbnails come back as 72px crops ("/s72-c/" or "=s72-c"); ask
// for a width that stays sharp on phone screens instead.
const BLOG_IMAGE_WIDTH = 1200;
const sharpenBlogImage = (url) => {
  if (!url || /\/img\/transparent\.gif$/.test(url)) return null;
  if (!/(blogger\.googleusercontent\.com|bp\.blogspot\.com|googleusercontent\.com)/.test(url)) return url;
  return url
    .replace(/\/(?:s\d+|w\d+(?:-h\d+)?)(?:-[a-z0-9-]+)?\/(?=[^/]+$)/i, `/w${BLOG_IMAGE_WIDTH}/`)
    .replace(/=(?:s\d+|w\d+(?:-h\d+)?)(?:-[a-z0-9-]+)?$/i, `=w${BLOG_IMAGE_WIDTH}`);
};

const normalizeBlogPost = (entry) => {
  const contentHtml = entry?.content?.$t || entry?.summary?.$t || "";
  const publishedAt = entry?.published?.$t || entry?.updated?.$t || null;
  const updatedAt = entry?.updated?.$t || null;
  const link =
    entry?.link?.find((item) => item.rel === "alternate")?.href || null;
  const thumbnail =
    sharpenBlogImage(entry?.["media$thumbnail"]?.url) ||
    sharpenBlogImage(extractFirstImage(contentHtml));
  const summarySource = entry?.summary?.$t || contentHtml;
  const summary = stripHtml(summarySource).replace(/\s+/g, " ").trim();
  const excerpt =
    summary.length > 360 ? `${summary.slice(0, 360).trim()}…` : summary;
  const labels = Array.isArray(entry?.category)
    ? entry.category.map((item) => item.term).filter(Boolean)
    : [];

  let uniqueId = entry?.id?.$t || link;
  if (!uniqueId) {
    uniqueId =
      typeof crypto.randomUUID === "function"
        ? crypto.randomUUID()
        : crypto.randomBytes(16).toString("hex");
  }

  const postDate = publishedAt ? new Date(publishedAt) : null;
  const year = postDate?.getFullYear() || null;
  const month = postDate ? postDate.getMonth() + 1 : null;

  return {
    id: uniqueId,
    title: decodeHtmlEntities(entry?.title?.$t || "Untitled post"),
    contentHtml,
    summary: excerpt,
    link: link || "https://phxwaitroom.blogspot.com/",
    thumbnail,
    publishedAt,
    updatedAt,
    author: entry?.author?.[0]?.name?.$t || "Regina",
    labels,
    year,
    month,
    monthLabel: month ? MONTH_NAMES[month - 1] : null,
  };
};

const buildArchive = (posts) => {
  const archiveMap = new Map();
  posts.forEach((post) => {
    if (!post.year || !post.month) {
      return;
    }
    const yearBucket = archiveMap.get(post.year) || {
      year: post.year,
      total: 0,
      months: new Map(),
    };
    yearBucket.total += 1;
    const monthCount = yearBucket.months.get(post.month) || 0;
    yearBucket.months.set(post.month, monthCount + 1);
    archiveMap.set(post.year, yearBucket);
  });

  return Array.from(archiveMap.values())
    .sort((a, b) => b.year - a.year)
    .map((bucket) => ({
      year: bucket.year,
      total: bucket.total,
      months: Array.from(bucket.months.entries())
        .sort((a, b) => b[0] - a[0])
        .map(([month, count]) => ({
          month,
          label: MONTH_NAMES[month - 1],
          count,
        })),
    }));
};

const blogFeedUrl = (params, postId) => {
  const url = new URL(BLOG_FEED_URL);
  if (postId) url.pathname = `${url.pathname.replace(/\/$/, "")}/${postId}`;
  url.searchParams.set("alt", "json");
  url.searchParams.delete("max-results");
  Object.entries(params).forEach(([key, value]) =>
    url.searchParams.set(key, String(value))
  );
  return url;
};

const fetchBlogFeed = async (startIndex, count) => {
  const response = await fetch(
    blogFeedUrl({ "start-index": startIndex, "max-results": count })
  );
  if (!response.ok) {
    throw new Error("Could not load the Wait Room blog feed");
  }
  const { feed } = await response.json();
  return { ...feed, entry: Array.isArray(feed?.entry) ? feed.entry : [] };
};

// Asks again from where Blogger stopped if it sends fewer posts than requested.
const fetchBlogEntries = async (startIndex, count) => {
  const entries = [];
  while (entries.length < count) {
    const { entry } = await fetchBlogFeed(
      startIndex + entries.length,
      count - entries.length
    );
    if (!entry.length) break;
    entries.push(...entry);
  }
  return entries;
};

const fetchWholeBlog = async () => {
  const feed = await fetchBlogFeed(1, BLOG_PAGE_SIZE);
  const total = Number(feed.openSearch$totalResults?.$t) || 0;
  const ranges = [];
  for (let start = feed.entry.length + 1; start <= total; start += BLOG_PAGE_SIZE) {
    ranges.push(
      fetchBlogEntries(start, Math.min(BLOG_PAGE_SIZE, total - start + 1))
    );
  }
  const rest = await Promise.all(ranges);
  return { feed, entries: feed.entry.concat(...rest) };
};

const loadBlogFeed = async () => {
  if (blogCache.payload && Date.now() - blogCache.timestamp < BLOG_CACHE_TTL) {
    return blogCache.payload;
  }

  const { feed, entries } = await fetchWholeBlog();
  const posts = entries
    .map((entry) => {
      // The full text of every post is too much for one response. It comes from /api/blog/posts/:id.
      const { contentHtml: _contentHtml, ...post } = normalizeBlogPost(entry);
      return post;
    })
    .filter((post) => Boolean(post.publishedAt))
    .sort(
      (a, b) =>
        new Date(b.publishedAt).getTime() - new Date(a.publishedAt).getTime()
    );

  const payload = {
    posts,
    archive: buildArchive(posts),
    source: {
      title: feed?.title?.$t || "The Wait Room",
      link:
        feed?.link?.find((item) => item.rel === "alternate")?.href ||
        "https://phxwaitroom.blogspot.com/",
    },
  };

  blogCache = {
    timestamp: Date.now(),
    payload,
  };

  return payload;
};

app.use(
  cors({
    origin: (origin, callback) => {
      if (!origin || allowedOrigins.includes(origin)) {
        return callback(null, true);
      }
      return callback(new Error("Not allowed by CORS"));
    },
    credentials: true,
  })
);
app.use(cookieParser());
app.use(express.json({ limit: "1mb" }));

const signToken = (expiresAt) =>
  crypto.createHmac("sha256", SESSION_SECRET).update(String(expiresAt)).digest("hex");

const createToken = () => {
  const expiresAt = Date.now() + SESSION_MAX_AGE;
  return `${expiresAt}.${signToken(expiresAt)}`;
};

const isValidToken = (token) => {
  if (!token || !SESSION_SECRET) {
    return false;
  }
  const [expiresAt, signature] = String(token).split(".");
  if (!expiresAt || !signature || Number(expiresAt) < Date.now()) {
    return false;
  }
  const expected = Buffer.from(signToken(expiresAt));
  const actual = Buffer.from(signature);
  return expected.length === actual.length && crypto.timingSafeEqual(expected, actual);
};

const requireAdmin = (req, res, next) => {
  if (!ADMIN_USERNAME || !ADMIN_PASSWORD) {
    return res
      .status(500)
      .json({ message: "Admin credentials missing on server" });
  }
  // Check for token in cookie first, then Authorization header (for backward compatibility)
  const tokenFromCookie = req.cookies?.adminToken;
  const authHeader = req.header("authorization") || "";
  const tokenFromHeader = authHeader.startsWith("Bearer ")
    ? authHeader.slice(7).trim()
    : null;
  const token = tokenFromCookie || tokenFromHeader;

  if (!token || !isValidToken(token)) {
    return res.status(401).json({ message: "Unauthorized" });
  }
  return next();
};

// One home can share an address, so these leave room for a whole family.
const limitRecipes = limitPerVisitor({ max: 30, windowMs: HOUR, message: BUSY_MESSAGE });
const limitMadeThis = limitPerVisitor({ max: 60, windowMs: HOUR, message: BUSY_MESSAGE });
const oncePerRetry = createOnce(2 * 60 * 1000);

const findTooLong = (body) => {
  const text = RECIPE_TEXT_LIMITS.find(
    ([field, , max]) => String(body[field] || "").trim().length > max
  );
  if (text) {
    return `${text[1]} must be ${text[2]} characters or fewer`;
  }
  const lists = [body.ingredients, body.steps].filter(Array.isArray);
  if (lists.some((lines) => lines.length > MAX_RECIPE_LINES)) {
    return `Ingredients and steps can have up to ${MAX_RECIPE_LINES} lines each`;
  }
  if (lists.some((lines) => lines.some((line) => String(line).length > MAX_LINE_LENGTH))) {
    return `Each ingredient or step must be ${MAX_LINE_LENGTH} characters or fewer`;
  }
  return null;
};

const sanitizeArray = (value, label) => {
  if (!Array.isArray(value) || !value.length) {
    throw new Error(`${label} must be a non-empty array`);
  }
  const cleaned = (label === "Steps" ? cleanSteps : cleanIngredients)(value);
  if (!cleaned.length) {
    throw new Error(`${label} must be a non-empty array`);
  }
  return cleaned;
};

const parseJson = (value) => {
  if (value == null) {
    return value;
  }
  if (typeof value === "string") {
    try {
      return JSON.parse(value);
    } catch (error) {
      return value;
    }
  }
  return value;
};

const mapRecipe = (row) => ({
  id: row.id,
  title: row.title,
  description: row.description,
  ingredients: parseJson(row.ingredients),
  steps: parseJson(row.steps),
  imageUrl: row.image_url,
  category: row.category || "dinner",
  submittedBy: row.submitted_by || null,
  prepTime: row.prep_time || null,
  cookTime: row.cook_time || null,
  serves: row.serves || null,
  likes: row.likes || 0,
  status: row.status,
  createdAt: row.created_at,
});

const mapFamilyItem = (row) => ({
  id: row.id,
  title: row.title,
  summary: row.summary,
  content: row.content,
  mediaType: row.media_type,
  mediaUrl: row.media_url,
  isPublished: Boolean(Number(row.is_published)),
  createdAt: row.created_at,
});

const fieldMap = {
  title: "title",
  summary: "summary",
  content: "content",
  mediaType: "media_type",
  mediaUrl: "media_url",
  isPublished: "is_published",
};

const toNullableString = (value) => {
  if (value === null || value === undefined) {
    return null;
  }
  const text = String(value).trim();
  return text || null;
};

const toBoolean = (value) => {
  if (typeof value === "boolean") {
    return value;
  }
  if (typeof value === "string") {
    return value.toLowerCase() === "true";
  }
  return Boolean(value);
};

app.get("/health", (_req, res) => {
  res.json({ status: "ok" });
});

// Check authentication status endpoint (public, but returns auth status)
app.get("/api/admin/check-auth", (req, res) => {
  const tokenFromCookie = req.cookies?.adminToken;
  const authHeader = req.header("authorization") || "";
  const tokenFromHeader = authHeader.startsWith("Bearer ")
    ? authHeader.slice(7).trim()
    : null;
  const token = tokenFromCookie || tokenFromHeader;

  const isAuthenticated = isValidToken(token);
  res.json({ authenticated: isAuthenticated });
});

app.post("/api/admin/login", (req, res) => {
  if (!ADMIN_USERNAME || !ADMIN_PASSWORD) {
    return res
      .status(500)
      .json({ message: "Admin credentials missing on server" });
  }
  const { username, password } = req.body || {};
  if (!username || !password) {
    return res
      .status(400)
      .json({ message: "Username and password are required" });
  }
  if (username !== ADMIN_USERNAME || password !== ADMIN_PASSWORD) {
    return res.status(401).json({ message: "Invalid credentials" });
  }
  const token = createToken();

  // Set HTTP-only cookie for persistent authentication
  const isProduction = process.env.NODE_ENV === "production";
  res.cookie("adminToken", token, {
    httpOnly: true,
    secure: isProduction,
    sameSite: "lax",
    maxAge: SESSION_MAX_AGE,
    path: "/",
  });

  return res.json({ token, message: "Signed in successfully" });
});

app.post("/api/admin/logout", requireAdmin, (req, res) => {
  // Clear the cookie
  res.clearCookie("adminToken", {
    httpOnly: true,
    secure: process.env.NODE_ENV === "production",
    sameSite: "lax",
    path: "/",
  });

  res.json({ message: "Logged out" });
});

app.get("/api/recipes", async (req, res, next) => {
  try {
    const { category, search, maxTotalTime } = req.query;
    let query = `SELECT id, title, description, ingredients, steps, image_url, category, submitted_by, prep_time, cook_time, serves, likes, status, created_at
                 FROM recipes
                 WHERE status = @status`;
    const params = { status: "approved" };

    // Filter by category
    if (category && RECIPE_CATEGORIES.includes(category)) {
      query += " AND category = @category";
      params.category = category;
    }

    // Search functionality
    if (search && search.trim()) {
      const searchTerm = `%${search.trim()}%`;
      query += ` AND (
        title LIKE @search
        OR description LIKE @search
        OR ingredients LIKE @search
      )`;
      params.search = searchTerm;
    }

    // Filter by total time (prep_time + cook_time)
    if (maxTotalTime) {
      const maxTime = parseInt(maxTotalTime, 10);
      if (!isNaN(maxTime) && maxTime > 0) {
        // Handle NULL values: COALESCE(prep_time, 0) + COALESCE(cook_time, 0) <= maxTime
        query += ` AND (COALESCE(prep_time, 0) + COALESCE(cook_time, 0)) <= @maxTotalTime`;
        params.maxTotalTime = maxTime;
      }
    }

    query += " ORDER BY datetime(created_at) DESC";

    const rows = await all(query, params);
    res.json(rows.map(mapRecipe));
  } catch (error) {
    next(error);
  }
});

app.post("/api/recipes", limitRecipes, async (req, res, next) => {
  try {
    const tooLong = findTooLong(req.body);
    if (tooLong) {
      return res.status(400).json({ message: tooLong });
    }
    const title = String(req.body.title || "").trim();
    const description = String(req.body.description || "").trim();
    if (!title || !description) {
      return res
        .status(400)
        .json({ message: "Title and description are required" });
    }
    const ingredients = sanitizeArray(req.body.ingredients, "Ingredients");
    const steps = sanitizeArray(req.body.steps, "Steps");

    const imageUrl = req.body.imageUrl
      ? String(req.body.imageUrl).trim()
      : null;
    const category = (req.body.category || "dinner").toLowerCase();
    const submittedBy = req.body.submittedBy
      ? String(req.body.submittedBy).trim()
      : null;
    const prepTime = req.body.prepTime ? parseInt(req.body.prepTime, 10) : null;
    const cookTime = req.body.cookTime ? parseInt(req.body.cookTime, 10) : null;
    const serves = req.body.serves ? parseInt(req.body.serves, 10) : null;

    if (!RECIPE_CATEGORIES.includes(category)) {
      return res.status(400).json({ message: "Invalid category" });
    }

    if (prepTime !== null && (isNaN(prepTime) || prepTime < 0 || prepTime > MAX_RECIPE_MINUTES)) {
      return res
        .status(400)
        .json({ message: "Prep time must be between 0 and 3 days (4320 minutes)" });
    }

    if (cookTime !== null && (isNaN(cookTime) || cookTime < 0 || cookTime > MAX_RECIPE_MINUTES)) {
      return res
        .status(400)
        .json({ message: "Cook time must be between 0 and 3 days (4320 minutes)" });
    }

    if (serves !== null && (isNaN(serves) || serves < 1)) {
      return res
        .status(400)
        .json({ message: "Serves must be a positive number" });
    }

    // The same recipe again is a retry after a dropped connection.
    const repeat = await get(
      `SELECT id FROM recipes
       WHERE status = 'pending' AND title = @title AND description = @description
         AND ingredients = @ingredients AND steps = @steps
         AND datetime(created_at) > datetime('now', '-1 day')`,
      {
        title,
        description,
        ingredients: JSON.stringify(ingredients),
        steps: JSON.stringify(steps),
      }
    );
    if (repeat) {
      return res.status(201).json({
        message: "Recipe submitted for review",
        recipeId: Number(repeat.id),
        status: "pending",
      });
    }

    const today = await get(
      `SELECT COUNT(*) AS total FROM recipes
       WHERE status = 'pending' AND datetime(created_at) > datetime('now', '-1 day')`
    );
    if (Number(today.total) >= MAX_RECIPES_PER_DAY) {
      return res.status(429).json({ message: BUSY_MESSAGE });
    }

    const result = await run(
      `INSERT INTO recipes (title, description, ingredients, steps, image_url, category, submitted_by, prep_time, cook_time, serves)
       VALUES (@title, @description, @ingredients, @steps, @image_url, @category, @submitted_by, @prep_time, @cook_time, @serves)`,
      {
        title,
        description,
        ingredients: JSON.stringify(ingredients),
        steps: JSON.stringify(steps),
        image_url: imageUrl,
        category,
        submitted_by: submittedBy,
        prep_time: prepTime,
        cook_time: cookTime,
        serves: serves,
      }
    );

    res.status(201).json({
      message: "Recipe submitted for review",
      recipeId: Number(result.lastInsertRowid),
      status: "pending",
    });
  } catch (error) {
    if (
      error.message.includes("Ingredients") ||
      error.message.includes("Steps")
    ) {
      return res.status(400).json({ message: error.message });
    }
    return next(error);
  }
});

app.get("/api/recipes/:id", async (req, res, next) => {
  const recipeId = Number.parseInt(req.params.id, 10);
  if (Number.isNaN(recipeId)) {
    return res.status(400).json({ message: "Invalid recipe id" });
  }
  try {
    const row = await get(
      `SELECT id, title, description, ingredients, steps, image_url, category, submitted_by, prep_time, cook_time, serves, likes, status, created_at
       FROM recipes
       WHERE id = @id AND status = 'approved'`,
      { id: recipeId }
    );
    if (!row) {
      return res.status(404).json({ message: "Recipe not found" });
    }
    res.json({ ...mapRecipe(row), madeThis: await listApprovedNotes(recipeId) });
  } catch (error) {
    next(error);
  }
});

app.post("/api/recipes/:id/made-this", limitMadeThis, async (req, res, next) => {
  const recipeId = Number.parseInt(req.params.id, 10);
  if (Number.isNaN(recipeId)) {
    return res.status(400).json({ message: "Invalid recipe id" });
  }
  try {
    const { name, note } = req.body || {};
    const retryKey = JSON.stringify([visitorOf(req), recipeId, name, note]);
    const result = await oncePerRetry(retryKey, () => recordMadeThis(recipeId, { name, note }));
    if (!result) {
      return res.status(404).json({ message: "Recipe not found" });
    }
    if (result.full) {
      return res.status(429).json({ message: BUSY_MESSAGE });
    }
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
});

app.get("/recipes/:id", async (req, res, next) => {
  try {
    const html = await renderRecipeSharePage(req);
    res.set("Cache-Control", "public, max-age=0, s-maxage=300, stale-while-revalidate=86400");
    res.type("html").send(html);
  } catch (error) {
    next(error);
  }
});

app.get("/api/family", async (_req, res, next) => {
  try {
    const rows = await all(
      `SELECT id, title, summary, content, media_type, media_url, is_published, created_at
       FROM family_items
       WHERE is_published = 1
       ORDER BY datetime(created_at) DESC`
    );
    res.json(rows.map(mapFamilyItem));
  } catch (error) {
    next(error);
  }
});

app.get("/api/blog/posts", async (_req, res, next) => {
  try {
    const payload = await loadBlogFeed();
    // Loading the whole blog takes several requests, so let the host's cache answer most visits.
    res.set(
      "Cache-Control",
      "public, max-age=0, s-maxage=900, stale-while-revalidate=86400"
    );
    res.json(payload);
  } catch (error) {
    next(error);
  }
});

// The number at the end of a post's id, such as 249 in "tag:blogger.com,1999:blog-1.post-249".
app.get("/api/blog/posts/:id(\\d+)", async (req, res, next) => {
  try {
    const response = await fetch(blogFeedUrl({}, req.params.id));
    if (response.status === 404 || response.status === 400) {
      return res.status(404).json({ message: "Post not found" });
    }
    if (!response.ok) {
      throw new Error("Could not load that Wait Room post");
    }
    const { entry } = await response.json();
    res.json(normalizeBlogPost(entry));
  } catch (error) {
    next(error);
  }
});

app.get("/api/admin/recipes", requireAdmin, async (req, res, next) => {
  const { status } = req.query;
  try {
    let filter = "";
    const params = {};
    if (status) {
      if (!RECIPE_STATUSES.includes(status)) {
        return res.status(400).json({ message: "Invalid status" });
      }
      filter = "WHERE status = @status";
      params.status = status;
    }
    const rows = await all(
      `SELECT id, title, description, ingredients, steps, image_url, category, submitted_by, prep_time, cook_time, serves, likes, status, created_at
       FROM recipes
       ${filter}
       ORDER BY datetime(created_at) DESC`,
      params
    );
    res.json(rows.map(mapRecipe));
  } catch (error) {
    next(error);
  }
});

app.patch("/api/admin/recipes/:id", requireAdmin, async (req, res, next) => {
  const recipeId = Number.parseInt(req.params.id, 10);
  if (Number.isNaN(recipeId)) {
    return res.status(400).json({ message: "Invalid recipe id" });
  }

  try {
    const updates = [];
    const params = { id: recipeId };

    // Handle status update
    if (req.body.status !== undefined) {
      const status = req.body.status;
      if (!RECIPE_STATUSES.includes(status)) {
        return res.status(400).json({ message: "Invalid status" });
      }
      updates.push("status = @status");
      params.status = status;
    }

    // Handle other field updates
    if (req.body.title !== undefined) {
      updates.push("title = @title");
      params.title = String(req.body.title).trim();
    }
    if (req.body.description !== undefined) {
      updates.push("description = @description");
      params.description = String(req.body.description).trim();
    }
    if (req.body.ingredients !== undefined) {
      const ingredients = sanitizeArray(req.body.ingredients, "Ingredients");
      updates.push("ingredients = @ingredients");
      params.ingredients = JSON.stringify(ingredients);
    }
    if (req.body.steps !== undefined) {
      const steps = sanitizeArray(req.body.steps, "Steps");
      updates.push("steps = @steps");
      params.steps = JSON.stringify(steps);
    }
    if (req.body.imageUrl !== undefined) {
      updates.push("image_url = @image_url");
      params.image_url = req.body.imageUrl
        ? String(req.body.imageUrl).trim()
        : null;
    }
    if (req.body.category !== undefined) {
      const category = String(req.body.category).toLowerCase();
      if (!RECIPE_CATEGORIES.includes(category)) {
        return res.status(400).json({ message: "Invalid category" });
      }
      updates.push("category = @category");
      params.category = category;
    }
    if (req.body.submittedBy !== undefined) {
      updates.push("submitted_by = @submitted_by");
      params.submitted_by = req.body.submittedBy
        ? String(req.body.submittedBy).trim()
        : null;
    }
    if (req.body.prepTime !== undefined) {
      const prepTime = req.body.prepTime
        ? parseInt(req.body.prepTime, 10)
        : null;
      if (prepTime !== null && (isNaN(prepTime) || prepTime < 0 || prepTime > MAX_RECIPE_MINUTES)) {
        return res
          .status(400)
          .json({ message: "Prep time must be between 0 and 3 days (4320 minutes)" });
      }
      updates.push("prep_time = @prep_time");
      params.prep_time = prepTime;
    }
    if (req.body.cookTime !== undefined) {
      const cookTime = req.body.cookTime
        ? parseInt(req.body.cookTime, 10)
        : null;
      if (cookTime !== null && (isNaN(cookTime) || cookTime < 0 || cookTime > MAX_RECIPE_MINUTES)) {
        return res
          .status(400)
          .json({ message: "Cook time must be between 0 and 3 days (4320 minutes)" });
      }
      updates.push("cook_time = @cook_time");
      params.cook_time = cookTime;
    }
    if (req.body.serves !== undefined) {
      const serves = req.body.serves ? parseInt(req.body.serves, 10) : null;
      if (serves !== null && (isNaN(serves) || serves < 1)) {
        return res
          .status(400)
          .json({ message: "Serves must be a positive number" });
      }
      updates.push("serves = @serves");
      params.serves = serves;
    }

    if (updates.length === 0) {
      return res.status(400).json({ message: "No valid fields to update" });
    }

    const result = await run(
      `UPDATE recipes SET ${updates.join(", ")} WHERE id = @id`,
      params
    );
    if (!result.rowsAffected) {
      return res.status(404).json({ message: "Recipe not found" });
    }
    res.json({ id: recipeId, message: "Recipe updated" });
  } catch (error) {
    if (
      error.message.includes("Ingredients") ||
      error.message.includes("Steps")
    ) {
      return res.status(400).json({ message: error.message });
    }
    next(error);
  }
});

app.delete("/api/admin/recipes/:id", requireAdmin, async (req, res, next) => {
  const recipeId = Number.parseInt(req.params.id, 10);
  if (Number.isNaN(recipeId)) {
    return res.status(400).json({ message: "Invalid recipe id" });
  }

  try {
    const result = await run("DELETE FROM recipes WHERE id = @id", { id: recipeId });
    if (!result.rowsAffected) {
      return res.status(404).json({ message: "Recipe not found" });
    }
    res.json({ message: "Recipe deleted", id: recipeId });
  } catch (error) {
    next(error);
  }
});

app.get("/api/admin/made-this", requireAdmin, async (req, res, next) => {
  const { status } = req.query;
  if (status && !MADE_THIS_STATUSES.includes(status)) {
    return res.status(400).json({ message: "Invalid status" });
  }
  try {
    res.json(await listNotesForAdmin(status));
  } catch (error) {
    next(error);
  }
});

app.patch("/api/admin/made-this/:id", requireAdmin, async (req, res, next) => {
  const id = Number.parseInt(req.params.id, 10);
  const { status } = req.body || {};
  if (Number.isNaN(id) || !MADE_THIS_STATUSES.includes(status)) {
    return res.status(400).json({ message: "Invalid request" });
  }
  try {
    if (!(await setNoteStatus(id, status))) {
      return res.status(404).json({ message: "Note not found" });
    }
    res.json({ id, status });
  } catch (error) {
    next(error);
  }
});

app.delete("/api/admin/made-this/:id", requireAdmin, async (req, res, next) => {
  const id = Number.parseInt(req.params.id, 10);
  if (Number.isNaN(id)) {
    return res.status(400).json({ message: "Invalid id" });
  }
  try {
    if (!(await deleteNote(id))) {
      return res.status(404).json({ message: "Note not found" });
    }
    res.json({ id });
  } catch (error) {
    next(error);
  }
});

app.get("/api/admin/family", requireAdmin, async (_req, res, next) => {
  try {
    const rows = await all(
      `SELECT id, title, summary, content, media_type, media_url, is_published, created_at
       FROM family_items
       ORDER BY datetime(created_at) DESC`
    );
    res.json(rows.map(mapFamilyItem));
  } catch (error) {
    next(error);
  }
});

app.post("/api/admin/family", requireAdmin, async (req, res, next) => {
  try {
    const title = String(req.body.title || "").trim();
    const summary = String(req.body.summary || "").trim();
    const mediaType = (req.body.mediaType || "article").toLowerCase();

    if (!title || !summary) {
      return res
        .status(400)
        .json({ message: "Title and summary are required" });
    }
    if (!["video", "article"].includes(mediaType)) {
      return res.status(400).json({ message: "Invalid media type" });
    }

    const result = await run(
      `INSERT INTO family_items (title, summary, content, media_type, media_url, is_published)
       VALUES (@title, @summary, @content, @media_type, @media_url, 1)`,
      {
        title,
        summary,
        content: toNullableString(req.body.content),
        media_type: mediaType,
        media_url: toNullableString(req.body.mediaUrl),
      }
    );

    res
      .status(201)
      .json({ message: "Entry published", id: Number(result.lastInsertRowid) });
  } catch (error) {
    next(error);
  }
});

app.patch("/api/admin/family/:id", requireAdmin, async (req, res, next) => {
  const entryId = Number.parseInt(req.params.id, 10);
  if (Number.isNaN(entryId)) {
    return res.status(400).json({ message: "Invalid entry id" });
  }

  try {
    const updates = [];
    const params = { id: entryId };

    Object.entries(fieldMap).forEach(([key, column]) => {
      if (req.body[key] === undefined) {
        return;
      }
      const paramKey = `${column}_${updates.length}`;
      if (key === "mediaType") {
        const normalizedType = String(req.body[key]).toLowerCase();
        if (!["video", "article"].includes(normalizedType)) {
          throw new Error("Invalid media type");
        }
        updates.push(`${column} = @${paramKey}`);
        params[paramKey] = normalizedType;
        return;
      }
      updates.push(`${column} = @${paramKey}`);
      params[paramKey] =
        key === "isPublished"
          ? toBoolean(req.body[key])
            ? 1
            : 0
          : toNullableString(req.body[key]);
    });

    if (!updates.length) {
      return res.status(400).json({ message: "No valid fields supplied" });
    }

    const result = await run(
      `UPDATE family_items SET ${updates.join(", ")} WHERE id = @id`,
      params
    );
    if (!result.rowsAffected) {
      return res.status(404).json({ message: "Entry not found" });
    }
    res.json({ message: "Entry updated" });
  } catch (error) {
    if (error.message === "Invalid media type") {
      return res.status(400).json({ message: error.message });
    }
    return next(error);
  }
});

// eslint-disable-next-line no-unused-vars
app.use((err, _req, res, _next) => {
  console.error(err);
  res.status(500).json({ message: "Internal server error" });
});

export default app;
