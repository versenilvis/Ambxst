// Run with node scripts/test-mail-actions.cjs; no inbox or clipboard access.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const utils = require.resolve('../modules/notifications/notification_utils.js');
const parse = vm.runInNewContext(fs.readFileSync(utils, 'utf8') + '\nmailActions');
const mail = (body, summary = 'test@gmail.com') => parse({appName: 'Ardia', summary, body});

assert.equal(parse({appName: 'Other', body: 'OTP 123456'}), null);
assert.equal(mail('Your verification code is 001234').code, '001234');
assert.equal(mail('Mã xác thực: 123 456').code, '123456');
assert.equal(mail('Code is:\n998877').code, '998877');
assert.equal(mail('Order 123456').code, '');
assert.equal(mail('Order 456789\n123456 is your login code', '2 new emails').code, '123456');
assert.equal(mail('OTP 123456\nOTP 654321', '2 new emails').code, '');
const link = 'https://auth.example.org/verify?token=abc&user=1';
assert.equal(mail('Verify your email: ' + link).url, link);
assert.equal(mail('Confirm: ' + link).host, 'auth.example.org');
assert.equal(mail('<a href="https://example.org/a?b=1&amp;c=2">Verify email</a>').url,
    'https://example.org/a?b=1&c=2');
assert.equal(mail('Confirm your email\nSee our privacy policy: https://example.org/policy').url, undefined);
assert.equal(mail('Confirm: ' + link, '2 new emails').url, undefined);
for (const target of ['', 'http://example.org/verify', 'https://example.org@other.org/verify',
    'https://example.org/unsubscribe', link + '…', link + ' ' + link]) {
    const result = mail('Verify your email: ' + target);
    assert.equal(result.url, undefined);
    assert.equal(result.confirm, true);
}
