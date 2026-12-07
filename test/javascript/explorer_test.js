const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync(require('node:path').join(__dirname, '../../app/assets/javascripts/explorer.js'), 'utf8');

const previews = {
  40: { flux: 490.8, sheet_area: 281.2, compressor_kw: null, passive_compatible: true, point: [240, 131.94] },
  63: { flux: 652.3, sheet_area: 132.9, compressor_kw: 35.3, passive_compatible: false, point: [349.25, 102.96] },
  80: { flux: 793.5, sheet_area: 173.9, compressor_kw: null, passive_compatible: false, point: [430, 77.64] }
};

function fixture(overrides = {}) {
  let submitted = false;
  const elements = {
    'temperature-explorer': {dataset: {previews: JSON.stringify({...previews, ...overrides})}},
    'explorer-temperature': {value:'40', listeners:{}, addEventListener(event, fn) { this.listeners[event] = fn; }},
    'curve-marker': {attributes:{}, setAttribute(key, value) { this.attributes[key] = value; }},
    'apply-temperature': {hidden:true, addEventListener(event, fn) { this.click = fn; }},
    'explorer-temperature-label': {},
    'explorer-readout': {},
    'radiator_temperature_c': {value:'40', form:{requestSubmit() { submitted = true; }}}
  };
  vm.runInNewContext(source, {document:{getElementById: id => elements[id]}, Intl});
  return {elements, wasSubmitted: () => submitted};
}

test('default preview displays the Rails radiator area, flux, and chart point', () => {
  const {elements:e} = fixture();
  assert.match(e['explorer-readout'].textContent, /490.8 W\/m²/);
  assert.match(e['explorer-readout'].textContent, /281.2 m²/);
  assert.match(e['explorer-readout'].textContent, /Passive temperature path meets ceilings/);
  assert.equal(e['curve-marker'].attributes.cy, '131.94');
  assert.equal(e['apply-temperature'].hidden, false);
});

test('large radiator areas are displayed in square kilometers', () => {
  const {elements:e} = fixture({40: {...previews[40], sheet_area: 2_345_678}});
  assert.match(e['explorer-readout'].textContent, /2.3 km²/);
});

test('nonpositive cooling shows no finite size instead of negative area', () => {
  const {elements:e} = fixture({40: {...previews[40], flux: -300, sheet_area: null, point: [240, 220]}});
  assert.match(e['explorer-readout'].textContent, /-300 W\/m²/);
  assert.match(e['explorer-readout'].textContent, /No finite radiator size/);
  assert.equal(e['curve-marker'].attributes.cy, '220');
});

test('slider updates preview then applies the temperature to the Rails form', () => {
  const {elements:e, wasSubmitted} = fixture();
  e['explorer-temperature'].value = '80';
  e['explorer-temperature'].listeners.input();
  assert.equal(e['explorer-temperature-label'].textContent, '80°C');
  assert.equal(e['curve-marker'].attributes.cx, '430');
  assert.match(e['explorer-readout'].textContent, /173.9 m²/);
  assert.match(e['explorer-readout'].textContent, /passive temperature path exceeds hardware ceilings/);
  e['apply-temperature'].click();
  assert.equal(e['radiator_temperature_c'].value, '80');
  assert.equal(wasSubmitted(), true);
});

test('heat-pump preview displays the Rails compressor power and radiator area', () => {
  const {elements:e} = fixture();
  e['explorer-temperature'].value = '63';
  e['explorer-temperature'].listeners.input();
  assert.match(e['explorer-readout'].textContent, /132.9 m²/);
  assert.match(e['explorer-readout'].textContent, /35.3 kW compressor power added/);
});

test('pages without the explorer do not fail', () => {
  assert.doesNotThrow(() => vm.runInNewContext(source, {document:{getElementById:()=>null}}));
});
