'use strict';
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

function digest(buffer) {
  return crypto.createHash('sha256').update(buffer).digest('hex');
}
function safePath(name) {
  return typeof name === 'string' && name.length > 0 &&
    !name.includes(String.fromCharCode(92)) && !name.startsWith('/') &&
    !name.split('/').some(part => !part || part === '.' || part === '..');
}
function verifyFixture(root, manifest) {
  assert.equal(manifest?.format, 'inu-backup-fixture');
  assert.equal(manifest?.schema, 1);
  assert.ok(Array.isArray(manifest.files) && manifest.files.length > 0);
  const seen = new Set();
  for (const entry of manifest.files) {
    assert.ok(safePath(entry.path), 'unsafe relative path');
    assert.ok(!seen.has(entry.path), 'duplicate manifest path');
    seen.add(entry.path);
    const target = path.resolve(root, entry.path);
    assert.ok(target.startsWith(path.resolve(root) + path.sep), 'path escaped fixture root');
    const bytes = fs.readFileSync(target);
    assert.equal(bytes.length, entry.size, 'size mismatch: ' + entry.path);
    assert.match(entry.sha256, /^[a-f0-9]{64}$/);
    assert.equal(digest(bytes), entry.sha256, 'checksum mismatch: ' + entry.path);
  }
  return seen.size;
}

const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'inu-restore-fixture-'));
try {
  const payload = Buffer.from('isolated deterministic recovery fixture\n', 'utf8');
  fs.writeFileSync(path.join(temp, 'sales.snapshot.json'), payload);
  const valid = {
    format: 'inu-backup-fixture',
    schema: 1,
    files: [{ path: 'sales.snapshot.json', size: payload.length, sha256: digest(payload) }]
  };
  assert.equal(verifyFixture(temp, valid), 1);
  console.log('PASS - valid fixture manifest and SHA-256');

  assert.throws(() => verifyFixture(temp, { ...valid, files: [{ ...valid.files[0], sha256: '0'.repeat(64) }] }), /checksum mismatch/);
  console.log('PASS - checksum mismatch rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, files: [{ ...valid.files[0], size: payload.length + 1 }] }), /size mismatch/);
  console.log('PASS - size mismatch rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, files: [{ ...valid.files[0], path: '../outside' }] }), /unsafe relative path/);
  console.log('PASS - path traversal rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, files: [{ ...valid.files[0], path: 'folder\\\\..\\\\outside' }] }), /unsafe relative path/);
  console.log('PASS - Windows path traversal rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, files: [valid.files[0], valid.files[0]] }), /duplicate manifest path/);
  console.log('PASS - duplicate manifest path rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, files: [{ ...valid.files[0], path: 'missing.snapshot.json' }] }), /ENOENT/);
  console.log('PASS - missing payload rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, schema: 99 }), /strictly equal/);
  console.log('PASS - unsupported manifest schema rejected');
} finally {
  fs.rmSync(temp, { recursive: true, force: true });
}
console.log('RC5 fixture regression: 7/7 passed; no database, credentials, or production backup accessed.');
