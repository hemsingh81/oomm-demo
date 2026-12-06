// In-memory to-do store. Each to-do: { id, title, done, due } where due is "YYYY-MM-DD" or null.
const DATE = /^\d{4}-\d{2}-\d{2}$/;

export function validDate(s) {
  return DATE.test(s) && !Number.isNaN(Date.parse(s)) && new Date(s).toISOString().startsWith(s);
}

export function createStore({ today = () => new Date().toISOString().slice(0, 10) } = {}) {
  const todos = new Map();
  let next = 1;
  const checkDue = (due) => (due === undefined || due === null || validDate(due) ? null : { error: 'due must be a date (YYYY-MM-DD)' });
  return {
    list({ done, overdue } = {}) {
      let all = [...todos.values()];
      if (done !== undefined) all = all.filter((t) => t.done === done);
      if (overdue) all = all.filter((t) => !t.done && t.due !== null && t.due < today());
      return all;
    },
    add({ title, due }) {
      const bad = checkDue(due);
      if (bad) return bad;
      const todo = { id: next++, title: String(title ?? ''), done: false, due: due ?? null };
      todos.set(todo.id, todo);
      return todo;
    },
    update(id, changes) {
      const todo = todos.get(id);
      if (!todo) return null;
      const bad = checkDue(changes.due);
      if (bad) return bad;
      if (changes.title !== undefined) todo.title = String(changes.title);
      if (changes.done !== undefined) todo.done = Boolean(changes.done);
      if (changes.due !== undefined) todo.due = changes.due;
      return todo;
    },
    remove(id) {
      return todos.delete(id);
    },
  };
}
