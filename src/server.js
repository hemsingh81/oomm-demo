import { createServer } from 'node:http';
import { createStore } from './store.js';

const store = createStore();

function send(res, status, body) {
  res.writeHead(status, { 'content-type': 'application/json' });
  res.end(body === undefined ? '' : JSON.stringify(body));
}

async function readJson(req) {
  let raw = '';
  for await (const chunk of req) raw += chunk;
  return raw ? JSON.parse(raw) : {};
}

export const server = createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');
  const match = url.pathname.match(/^\/todos(?:\/(\d+))?$/);
  if (!match) return send(res, 404, { error: 'not found' });
  const id = match[1] ? Number(match[1]) : null;
  try {
    if (req.method === 'GET' && id === null) {
      const done = url.searchParams.get('done');
      return send(res, 200, store.list({ ...(done === null ? {} : { done: done === 'true' }), overdue: url.searchParams.get('overdue') === 'true' }));
    }
    if (req.method === 'POST' && id === null) {
      const result = store.add(await readJson(req));
      return result.error ? send(res, 400, result) : send(res, 201, result);
    }
    if (req.method === 'PATCH' && id !== null) {
      const todo = store.update(id, await readJson(req));
      if (!todo) return send(res, 404, { error: 'not found' });
      return todo.error ? send(res, 400, todo) : send(res, 200, todo);
    }
    if (req.method === 'DELETE' && id !== null) {
      return store.remove(id) ? send(res, 204) : send(res, 404, { error: 'not found' });
    }
    return send(res, 405, { error: 'method not allowed' });
  } catch {
    return send(res, 400, { error: 'invalid JSON' });
  }
});

if (import.meta.url === `file://${process.argv[1]}`) {
  server.listen(process.env.PORT || 3000, () => console.log('to-do API on port', server.address().port));
}
