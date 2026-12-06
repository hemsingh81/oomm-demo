import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createStore } from '../src/store.js';

const store = () => createStore({ today: () => '2026-02-01' });

test('a to-do keeps its due date (criterion 1)', () => {
  assert.equal(store().add({ title: 'Pay rent', due: '2026-01-31' }).due, '2026-01-31');
});

test('an invalid due date is refused and nothing is added (criterion 2)', () => {
  const s = store();
  assert.deepEqual(s.add({ title: 'x', due: '31/01/2026' }), { error: 'due must be a date (YYYY-MM-DD)' });
  assert.deepEqual(s.list(), []);
});

test('only open to-dos past their date are overdue (criterion 3)', () => {
  const s = store();
  s.add({ title: 'late', due: '2026-01-31' });
  const done = s.add({ title: 'late but done', due: '2026-01-30' });
  s.update(done.id, { done: true });
  s.add({ title: 'later', due: '2026-03-01' });
  assert.deepEqual(s.list({ overdue: true }).map((t) => t.title), ['late']);
});

test('without a due date it is null (criterion 4)', () => {
  assert.equal(store().add({ title: 'a' }).due, null);
});
