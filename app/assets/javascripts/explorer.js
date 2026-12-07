(() => {
  const explorer = document.getElementById('temperature-explorer');
  if (!explorer) return;
  const slider = document.getElementById('explorer-temperature');
  const marker = document.getElementById('curve-marker');
  const apply = document.getElementById('apply-temperature');
  const label = document.getElementById('explorer-temperature-label');
  const readout = document.getElementById('explorer-readout');
  const previews = JSON.parse(explorer.dataset.previews);
  const fmt = new Intl.NumberFormat(undefined, { maximumFractionDigits: 1 }).format;
  const update = () => {
    const temperature = Number(slider.value);
    const { flux, sheet_area: sheetArea, compressor_kw: compressorKw, passive_compatible: passive, point: [x, y] } = previews[temperature];
    let area = 'No finite radiator size';
    if (sheetArea !== null) {
      const [value, unit] = sheetArea >= 1e6 ? [sheetArea / 1e6, 'km²'] : [sheetArea, 'm²'];
      area = `${fmt(value)} ${unit} of radiator sheets`;
    }
    let path = 'Radiative size only: passive temperature path exceeds hardware ceilings';
    if (compressorKw !== null) {
      path = `Heat pump: ${fmt(compressorKw)} kW compressor power added`;
    } else if (passive) {
      path = 'Passive temperature path meets ceilings';
    }
    label.textContent = `${temperature}°C`;
    readout.textContent = `${fmt(flux)} W/m² net cooling per face · ${area} · ${path}`;
    marker.setAttribute('cx', String(x));
    marker.setAttribute('cy', String(y));
  };
  slider.addEventListener('input', update);
  apply.hidden = false;
  apply.addEventListener('click', () => {
    const input = document.getElementById('radiator_temperature_c');
    input.value = slider.value;
    input.form.requestSubmit();
  });
  update();
})();
