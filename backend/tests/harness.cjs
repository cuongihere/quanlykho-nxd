#!/usr/bin/env node
'use strict';
/** Test-only line-delimited JSON adapter around the production Apps Script code.
 * node backend/tests/harness.cjs
 * Input = complete protocol request. Output = doPost response, one line each.
 * Preconfigured devices pc/android, token = 64 lowercase 'a' characters.
 * Never deploy this file to Google Apps Script.
 */
const readline = require('node:readline');
const crypto = require('node:crypto');
const {harness, TOKEN} = require('./fake_gas.cjs');
const h = harness();
const lines = readline.createInterface({input: process.stdin, crlfDelay: Infinity});
lines.on('line', (line) => {
  try {
    const input = JSON.parse(line);
    if (input.action === 'testRegister') {
      h.state.props[`DEVICE_${input.deviceId}`] = JSON.stringify({hash: crypto.createHash('sha256').update(input.token || TOKEN).digest('hex')});
      process.stdout.write(JSON.stringify({ok: true, testOnly: true}) + '\n');
    } else if (input.action === 'testFault') {
      if (typeof input.failBatch === 'boolean') h.state.failBatch = input.failBatch;
      if (typeof input.locked === 'boolean') h.state.locked = input.locked;
      process.stdout.write(JSON.stringify({ok: true, testOnly: true}) + '\n');
    } else {
      const output = h.call(input, input.deviceId || 'pc', input.token || TOKEN);
      process.stdout.write(JSON.stringify(output) + '\n');
    }
  } catch (error) {
    process.stdout.write(JSON.stringify({ok: false, error: {code: 'TEST_HARNESS_ERROR', message: error.message, retryable: false, details: {}}}) + '\n');
  }
});
