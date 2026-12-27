const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync(require.resolve('../modules/services/screenshot_geometry.js'), 'utf8');
const crop = vm.runInNewContext(source + '\ncrop');

const laptop = {x: -1600, y: 100, width: 1600, height: 1000};
const frame = {width: 2560, height: 1600};
assert.equal(crop(laptop, frame, -1500, 150, 400, 200), '640x320+160+80');
assert.equal(crop(laptop, laptop, -1500, 150, 400, 200), '400x200+100+50');
assert.equal(crop(laptop, frame, -1610, 90, 20, 20), '16x16+0+0');
assert.equal(crop(laptop, frame, 0, 120, 50, 50), null);
const portrait = {x: 0, y: 0, width: 900, height: 1600};
assert.equal(crop(portrait, {width: 1440, height: 2560}, 850, 1500, 100, 150), '80x160+1360+2400');
