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

test('no false matches on look-alike words', () => {
  assert.equal(isRussia({ podManual: 'Prussiaport, Germany' }), false);
  assert.equal(isRussia({ buyerCountry: 'Belarus' }), false);
  assert.equal(isRussia({}), false);
});

test('allowed banks', () => {
  const all = ['currency_cloud', 'dbs', 'yes_bank', 'sberbank'];
  assert.deepEqual(allowedBanks(true, all), ['sberbank']);
  assert.deepEqual(allowedBanks(false, all), ['currency_cloud', 'dbs', 'yes_bank']);
});
