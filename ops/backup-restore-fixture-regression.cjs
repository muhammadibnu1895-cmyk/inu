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
    !/^[a-z]:/i.test(name) && !path.posix.isAbsolute(name) &&
    !name.split('/').some(part => !part || part === '.' || part === '..');
}
function verifyFixture(root, manifest) {
  assert.equal(manifest?.format, 'inu-backup-fixture');
  assert.equal(manifest?.schema, 1);
  assert.ok(Array.isArray(manifest.files) && manifest.files.length > 0);
  const rootReal = fs.realpathSync(root);
  const seen = new Set();
  for (const entry of manifest.files) {
    assert.ok(safePath(entry.path), 'unsafe relative path');
    assert.ok(!seen.has(entry.path), 'duplicate manifest path');
    seen.add(entry.path);
    const target = path.resolve(rootReal, entry.path);
    assert.ok(target.startsWith(rootReal + path.sep), 'path escaped fixture root');
    const stat = fs.lstatSync(target);
    assert.ok(stat.isFile() && !stat.isSymbolicLink(), 'payload must be a regular non-symlink file');
    const realTarget = fs.realpathSync(target);
    assert.ok(realTarget.startsWith(rootReal + path.sep), 'resolved payload escaped fixture root');
    const bytes = fs.readFileSync(realTarget);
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
  console.log('PASS - POSIX path traversal rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, files: [{ ...valid.files[0], path: 'folder\\\\..\\\\outside' }] }), /unsafe relative path/);
  console.log('PASS - Windows path traversal rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, files: [{ ...valid.files[0], path: 'C:/outside/payload.bin' }] }), /unsafe relative path/);
  console.log('PASS - Windows drive-absolute path rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, files: [{ ...valid.files[0], path: '//server/share/payload.bin' }] }), /unsafe relative path/);
  console.log('PASS - network/UNC-style absolute path rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, files: [valid.files[0], valid.files[0]] }), /duplicate manifest path/);
  console.log('PASS - duplicate manifest path rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, files: [{ ...valid.files[0], path: 'missing.snapshot.json' }] }), /ENOENT/);
  console.log('PASS - missing payload rejected');

  assert.throws(() => verifyFixture(temp, { ...valid, schema: 99 }), /strictly equal/);
  console.log('PASS - unsupported manifest schema rejected');

  const outside = path.join(os.tmpdir(), 'inu-outside-' + process.pid + '.txt');
  fs.writeFileSync(outside, payload);
  try {
    fs.symlinkSync(outside, path.join(temp, 'linked.snapshot.json'));
    assert.throws(() => verifyFixture(temp, { ...valid, files: [{ ...valid.files[0], path: 'linked.snapshot.json' }] }), /regular non-symlink/);
    console.log('PASS - symlink payload rejected');
  } finally {
    fs.rmSync(outside, { force: true });
  }

  // Disposable authenticated-encryption round-trip: generated key/nonce exist only in this process.
  const restoreDir = path.join(temp, 'isolated-restore');
  fs.mkdirSync(restoreDir);
  const fixtureKey = crypto.randomBytes(32);
  const fixtureIv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', fixtureKey, fixtureIv);
  const encrypted = Buffer.concat([cipher.update(payload), cipher.final()]);
  const authTag = cipher.getAuthTag();
  const decrypted = crypto.createDecipheriv('aes-256-gcm', fixtureKey, fixtureIv);
  decrypted.setAuthTag(authTag);
  const restored = Buffer.concat([decrypted.update(encrypted), decrypted.final()]);
  fs.writeFileSync(path.join(restoreDir, 'sales.snapshot.json'), restored);
  assert.deepEqual(fs.readFileSync(path.join(restoreDir, 'sales.snapshot.json')), payload);
  console.log('PASS - AES-256-GCM fixture decrypts into isolated restore directory');

  assert.throws(() => {
    const wrongKey = crypto.randomBytes(32);
    const dec = crypto.createDecipheriv('aes-256-gcm', wrongKey, fixtureIv);
    dec.setAuthTag(authTag);
    dec.update(encrypted);
    dec.final();
  }, /authenticate|Unsupported state|unable to authenticate/i);
  console.log('PASS - wrong ephemeral key rejected');

  assert.throws(() => {
    const tampered = Buffer.from(encrypted);
    tampered[0] ^= 0x01;
    const dec = crypto.createDecipheriv('aes-256-gcm', fixtureKey, fixtureIv);
    dec.setAuthTag(authTag);
    dec.update(tampered);
    dec.final();
  }, /authenticate|Unsupported state|unable to authenticate/i);
  console.log('PASS - modified ciphertext rejected by authentication tag');

  assert.throws(() => {
    const tamperedTag = Buffer.from(authTag);
    tamperedTag[0] ^= 0x01;
    const dec = crypto.createDecipheriv('aes-256-gcm', fixtureKey, fixtureIv);
    dec.setAuthTag(tamperedTag);
    dec.update(encrypted);
    dec.final();
  }, /authenticate|Unsupported state|unable to authenticate/i);
  console.log('PASS - modified authentication tag rejected');

console.log('RC5 isolated fixture regression: 15/15 passed; ephemeral test key only; no database, credentials, or production backup accessed.');
} finally {
  fs.rmSync(temp, { recursive: true, force: true });
}
