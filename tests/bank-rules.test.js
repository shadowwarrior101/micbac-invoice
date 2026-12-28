// Run: node --test
const test = require('node:test');
const assert = require('node:assert/strict');
const { isRussia, allowedBanks } = require('../js/bank-rules.js');

test('picker destination in Russia', () => {
  assert.equal(isRussia({ podLabel: 'Vladivostok Port, Russia' }), true);
  assert.equal(isRussia({ podLabel: 'St. Petersburg Port, Russia' }), true);
});

test('typed destination wins over the picker, either way', () => {
  assert.equal(isRussia({ podLabel: 'Jebel Ali, UAE', podManual: 'Novorossiysk, RUSSIAN FEDERATION' }), true);
  assert.equal(isRussia({ podLabel: 'Vladivostok Port, Russia', podManual: 'Jebel Ali, UAE' }), false);
});

test('quotation buyer country', () => {
  assert.equal(isRussia({ podLabel: 'To be discussed', buyerCountry: 'RUSSIA' }), true);
  assert.equal(isRussia({ buyerCountry: 'Россия' }), true);
  assert.equal(isRussia({ buyerCountry: 'Germany' }), false);
});

test('Russian port names typed without the country', () => {
  for (const p of ['Novorossiysk', 'NOVOROSSIISK PORT', 'St. Petersburg', 'Saint-Petersburg',
    'Ust-Luga', 'Vladivostok', 'Vostochny port', 'Vostochnyy', 'Kozmino', 'KOZMINO PORT', 'Rostov-on-Don', 'Kaliningrad',
    'Moscow (Vorsino)', 'Петропавловск', 'Владивосток', 'Petropavlovsk-Kamchatsky']) {
    const want = p !== 'Петропавловск'; // not in the list (Petropavl is also in Kazakhstan)
    assert.equal(isRussia({ podManual: p }), want, p);
  }
});

test('Russian UN/LOCODE typed on its own', () => {
  assert.equal(isRussia({ podManual: 'RUVVO' }), true);
  assert.equal(isRussia({ podManual: 'RU LED' }), true);
  assert.equal(isRussia({ podManual: 'rural depot' }), false);
  assert.equal(isRussia({ podManual: 'AEJEA' }), false);
});

test('no false matches on look-alike words', () => {
  assert.equal(isRussia({ podManual: 'Azovstal, Ukraine' }), false);
  assert.equal(isRussia({ podManual: 'Rostock, Germany' }), false);
  assert.equal(isRussia({ podManual: 'Petropavl, Kazakhstan' }), false);
  assert.equal(isRussia({ podManual: 'Prussiaport, Germany' }), false);
  assert.equal(isRussia({ buyerCountry: 'Belarus' }), false);
  assert.equal(isRussia({}), false);
});

test('allowed banks', () => {
  const all = ['currency_cloud', 'dbs', 'yes_bank', 'sberbank'];
  assert.deepEqual(allowedBanks(true, all), ['sberbank']);
  assert.deepEqual(allowedBanks(false, all), ['currency_cloud', 'dbs', 'yes_bank']);
});

// The database re-checks the bank on save with its own copy of the port list.
test('the database port list matches RUSSIA_NAMES', () => {
  const fs = require('node:fs'), path = require('node:path');
  const { RUSSIA_NAMES } = require('../js/bank-rules.js');
  const dir = path.join(__dirname, '../supabase/migrations');
  // The newest migration that (re)defines the list is the one in force.
  const sql = fs.readdirSync(dir).sort().map((f) => fs.readFileSync(path.join(dir, f), 'utf8'))
    .filter((s) => s.includes('-- RUSSIA_NAMES start')).pop();
  const block = sql.split('-- RUSSIA_NAMES start')[1].split('-- RUSSIA_NAMES end')[0];
  assert.deepEqual([...block.matchAll(/'([^']+)'/g)].map((m) => m[1]), RUSSIA_NAMES);
});
