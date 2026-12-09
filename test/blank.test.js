import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createStore } from '../src/store.js';

for (const title of ['', '   ', undefined]) {
  test(`refuses the title ${JSON.stringify(title)}`, () => {
    const s = createStore();
    assert.deepEqual(s.add({ title }), { error: 'title is required' });
    assert.deepEqual(s.list(), []);
  });
}

test('trims a title', () => {
  assert.equal(createStore().add({ title: '  Buy milk ' }).title, 'Buy milk');
});
