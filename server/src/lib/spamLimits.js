// Limits on what visitors can send without signing in. The per-visitor counts
// live in memory, so each server instance keeps its own and forgets them on
// restart. The daily caps read the database, so they hold across instances.
const MAX_TRACKED = 5000;

export const visitorOf = (req) => req.get("x-real-ip") || req.socket.remoteAddress || "unknown";

const dropExpired = (map, isExpired) => {
  if (map.size < MAX_TRACKED) return;
  for (const [key, value] of map) {
    if (isExpired(value)) map.delete(key);
  }
};

export const limitPerVisitor = ({ max, windowMs, message }) => {
  const windows = new Map();
  return (req, res, next) => {
    const now = Date.now();
    dropExpired(windows, (window) => window.endsAt <= now);

    const visitor = visitorOf(req);
    let window = windows.get(visitor);
    if (!window || window.endsAt <= now) {
      window = { count: 0, endsAt: now + windowMs };
      windows.set(visitor, window);
    }
    window.count += 1;
    if (window.count > max) {
      res.set("Retry-After", String(Math.ceil((window.endsAt - now) / 1000)));
      return res.status(429).json({ message });
    }
    return next();
  };
};

// Runs `work` once per key within the window. A repeat, even one that arrives
// while the first is still running, gets the first one's result.
export const createOnce = (windowMs) => {
  const runs = new Map();
  return (key, work) => {
    const now = Date.now();
    dropExpired(runs, (run) => run.endsAt <= now);

    const existing = runs.get(key);
    if (existing && existing.endsAt > now) return existing.result;

    const run = { endsAt: now + windowMs, result: work() };
    runs.set(key, run);
    run.result.catch(() => {
      if (runs.get(key) === run) runs.delete(key);
    });
    return run.result;
  };
};
