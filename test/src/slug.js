// Turn a title into a URL slug. Intentionally minimal: tasks in the sandbox
// ask the agents to extend it (max length, accents, ...).
export function slugify(title) {
  return title
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
}
