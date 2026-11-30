const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync(require('node:path').join(__dirname, '../../app/assets/javascripts/explorer.js'), 'utf8');

function fixture(overrides = {}) {
  let submitted = false;
  const elements = {
    'temperature-explorer': {dataset: {emissivity:'0.9', sink:'3', absorbed:'0', sides:'1', chartMax:'1300', viewPercent:'100', baseLoad:'138000', sunlight:'1', batteryEfficiency:'0.9', junctionLimit:'90', inletLimit:'45', junctionDelta:'25', coolantRise:'10', approach:'5', pumpEnabled:'0', carnotPercent:'35', ...overrides}},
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

test('default preview shows independently calculated radiator area and flux', () => {
  const {elements:e} = fixture();
  assert.match(e['explorer-readout'].textContent, /490.8 W\/m²/);
  assert.match(e['explorer-readout'].textContent, /281.2 m²/);
  assert.equal(e['apply-temperature'].hidden, false);
});

test('two exposed faces halve the physical sheet area', () => {
  const {elements:e} = fixture({sides:'2'});
  assert.match(e['explorer-readout'].textContent, /140.6 m²/);
});

test('nonpositive cooling shows no finite size instead of negative area', () => {
  const {elements:e} = fixture({absorbed:'1500'});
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

test('partial radiator exposure enlarges the physical sheet area', () => {
  const {elements:e} = fixture({viewPercent:'50'});
  assert.match(e['explorer-readout'].textContent, /562.4 m²/);
});

test('zero radiator exposure does not produce a finite cooling area', () => {
  const {elements:e} = fixture({viewPercent:'0'});
  assert.match(e['explorer-readout'].textContent, /No finite radiator size/);
});

test('heat-pump preview includes compressor heat in the radiator area', () => {
  const {elements:e} = fixture({pumpEnabled:'1', sides:'2'});
  e['explorer-temperature'].value = '63';
  e['explorer-temperature'].listeners.input();
  assert.match(e['explorer-readout'].textContent, /132.9 m²/);
  assert.match(e['explorer-readout'].textContent, /35.3 kW compressor power added/);
});

test('pages without the explorer do not fail', () => {
  assert.doesNotThrow(() => vm.runInNewContext(source, {document:{getElementById:()=>null}}));
});
