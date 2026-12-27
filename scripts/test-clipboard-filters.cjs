// Run with node scripts/test-clipboard-filters.cjs. Uses synthetic clipboard entries only.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require.resolve('../modules/widgets/dashboard/clipboard/clipboard_utils.js');
const { colorValue, matchesFilter } = vm.runInNewContext(fs.readFileSync(path, 'utf8') + '({ colorValue, matchesFilter })', {
    Qt: { rgba: (...channels) => channels, hsla: (...channels) => channels }
});

assert.equal(colorValue(' #aBe '), '#aabbee');
assert.equal(colorValue('#1234'), '#44112233');
assert.equal(colorValue('#ff007780'), '#80ff0077');
assert.deepEqual(colorValue('rgb(255, 0, 51)'), [1, 0, 0.2, 1]);
assert.deepEqual(colorValue('rgba(100% 0% 20% / 50%)'), [1, 0, 0.2, 0.5]);
assert.deepEqual(colorValue('hsl(-90deg, 100%, 50%)'), [0.75, 1, 0.5, 1]);
for (const invalid of ['#12', '#12345', 'cafe', 'rgb(256,0,1)', 'hsl(30,0,0)', 'red #123'])
    assert.equal(colorValue(invalid), null);

const entries = [
    { preview: 'https://example.org/photo.png' },
    { preview: '  #334455 ', alias: 'Ocean' },
    { preview: '[Image]', isImage: true, alias: 'Wallpaper' },
    { preview: '[File] Example.JPEG', isFile: true },
    { preview: '[File] note.txt', isFile: true },
    { preview: 'ordinary text', alias: '#abcdef' }
];
const select = (category, query) => entries.filter(item => matchesFilter(item, category, query));
assert.deepEqual(select('Links'), [entries[0]]);
assert.deepEqual(select('Image'), [entries[2], entries[3]]);
assert.deepEqual(select('Color'), [entries[1]]);
assert.deepEqual(select('Color', 'ocean'), [entries[1]]);
assert.deepEqual(select('Image', 'wall'), [entries[2]]);
assert.deepEqual(select('Image', 'example'), [entries[3]]);
assert.deepEqual(select('Links', 'ocean'), []);
