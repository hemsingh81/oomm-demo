import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createStore } from '../src/store.js';

test('adds and lists to-dos', () => {
  const s = createStore();
  s.add({ title: 'Buy milk' });
  assert.deepEqual(s.list(), [{ id: 1, title: 'Buy milk', done: false, due: null }]);
});

test('filters by done', () => {
  const s = createStore();
  s.add({ title: 'a' });
  const b = s.add({ title: 'b' });
  s.update(b.id, { done: true });
  assert.deepEqual(s.list({ done: true }).map((t) => t.title), ['b']);
});

test('removes a to-do', () => {
  const s = createStore();
  const a = s.add({ title: 'a' });
  assert.equal(s.remove(a.id), true);
  assert.deepEqual(s.list(), []);
});
