// In-memory to-do store. Each to-do: { id, title, done }.
export function createStore() {
  const todos = new Map();
  let next = 1;
  return {
    list({ done } = {}) {
      const all = [...todos.values()];
      return done === undefined ? all : all.filter((t) => t.done === done);
    },
    add({ title }) {
      const clean = String(title ?? '').trim();
      if (!clean) return { error: 'title is required' };
      const todo = { id: next++, title: clean, done: false };
      todos.set(todo.id, todo);
      return todo;
    },
    update(id, changes) {
      const todo = todos.get(id);
      if (!todo) return null;
      if (changes.title !== undefined) todo.title = String(changes.title);
      if (changes.done !== undefined) todo.done = Boolean(changes.done);
      return todo;
    },
    remove(id) {
      return todos.delete(id);
    },
  };
}
