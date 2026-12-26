// Review history for Shanji (v1.0.5 candidate, built on the cloud v1.0.4
// export). Pure functions over an event list so they can be unit-tested
// outside AIUI; storage wrappers take a wx-like object.
//
// Event: { cardId, rating: 'again'|'hard'|'good', at: epochMs, exam: bool }
// Stored under HISTORY_KEY ('shanji_history'), capped at MAX_EVENTS.
// No history -> summarize() returns nulls, never fake zeros: the home
// page hides the stats line until at least one real review is recorded.

export const MAX_EVENTS = 1000;
const DAY_MS = 86400000;
const RATINGS = ['again', 'hard', 'good'];

export function isValidEvent(ev) {
  return !!ev && typeof ev.cardId === 'string' && ev.cardId.length > 0 &&
    RATINGS.indexOf(ev.rating) >= 0 &&
    typeof ev.at === 'number' && isFinite(ev.at) && ev.at > 0;
}

export function sanitizeHistory(list) {
  if (!Array.isArray(list)) return [];
  const out = [];
  for (const ev of list) {
    if (isValidEvent(ev)) {
      out.push({ cardId: ev.cardId, rating: ev.rating, at: ev.at, exam: !!ev.exam });
    }
  }
  out.sort((a, b) => a.at - b.at);
  return out.slice(-MAX_EVENTS);
}

export function appendEvent(list, ev) {
  const clean = sanitizeHistory(list);
  if (!isValidEvent(ev)) return clean;
  clean.push({ cardId: ev.cardId, rating: ev.rating, at: ev.at, exam: !!ev.exam });
  clean.sort((a, b) => a.at - b.at);
  return clean.slice(-MAX_EVENTS);
}

// Undo support: remove the most recent event for this card (the one the
// undone rating just wrote). No match -> list unchanged.
export function removeLastForCard(list, cardId) {
  const clean = sanitizeHistory(list);
  for (let i = clean.length - 1; i >= 0; i--) {
    if (clean[i].cardId === cardId) {
      clean.splice(i, 1);
      break;
    }
  }
  return clean;
}

function dayStart(ms) {
  const d = new Date(ms);
  d.setHours(0, 0, 0, 0);
  return d.getTime();
}

// summarize(list, now) -> {
//   total, todayCount, last7Count, streakDays, recallRate7d
// }
// streakDays counts consecutive local days with >=1 review ending today
// or yesterday (today not yet reviewed does not break the streak).
// recallRate7d = share of last-7-day events rated hard/good (not again);
// null when there are no events in the window.
export function summarize(list, now) {
  const clean = sanitizeHistory(list);
  const today = dayStart(now);
  let todayCount = 0;
  let recalledToday = 0;
  let last7Count = 0;
  let recalled7 = 0;
  const days = {};
  for (const ev of clean) {
    const d = dayStart(ev.at);
    days[d] = true;
    if (d === today) { todayCount++; if (ev.rating !== 'again') recalledToday++; }
    if (ev.at >= today - 6 * DAY_MS && ev.at < today + DAY_MS) {
      last7Count++;
      if (ev.rating !== 'again') recalled7++;
    }
  }
  let streak = 0;
  let cursor = days[today] ? today : today - DAY_MS;
  while (days[cursor]) {
    streak++;
    cursor -= DAY_MS;
  }
  return {
    total: clean.length,
    todayCount: todayCount,
    todayRecallRate: todayCount > 0 ? recalledToday / todayCount : null,
    last7Count: last7Count,
    streakDays: streak,
    recallRate7d: last7Count > 0 ? recalled7 / last7Count : null,
  };
}

export function loadHistory(wxLike, key) {
  try {
    let raw = wxLike.getStorageSync(key);
    if (typeof raw === 'string' && raw) {
      try { raw = JSON.parse(raw); } catch (e) { return []; }
    }
    return sanitizeHistory(raw);
  } catch (e) {
    return [];
  }
}

export function saveHistory(wxLike, key, list) {
  const clean = sanitizeHistory(list);
  try {
    wxLike.setStorageSync(key, clean);
    let back = wxLike.getStorageSync(key);
    if (typeof back === 'string') {
      try { back = JSON.parse(back); } catch (e) { back = null; }
    }
    if (JSON.stringify(back) !== JSON.stringify(clean)) {
      wxLike.setStorageSync(key, JSON.stringify(clean));
    }
    return true;
  } catch (e) {
    try { wxLike.setStorageSync(key, JSON.stringify(clean)); return true; }
    catch (e2) { return false; }
  }
}

export function recordReview(wxLike, key, ev) {
  const next = appendEvent(loadHistory(wxLike, key), ev);
  saveHistory(wxLike, key, next);
  return next;
}

export function undoReview(wxLike, key, cardId) {
  const next = removeLastForCard(loadHistory(wxLike, key), cardId);
  saveHistory(wxLike, key, next);
  return next;
}
