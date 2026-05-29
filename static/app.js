const state = {
  rows: [],
  columns: [],
  page: 1,
  pageSize: 20,
  summary: null,
  files: [],
  sheets: [],
};

async function fetchJSON(url) {
  const res = await fetch(url, { cache: 'no-store' });
  if (!res.ok) throw new Error(`${url} failed`);
  return res.json();
}

async function refreshDashboard() {
  const refreshResult = await fetchJSON('/api/refresh');
  const [summary, data, files, sheets, bySource] = await Promise.all([
    fetchJSON('/api/summary'),
    fetchJSON('/api/data'),
    fetchJSON('/api/files'),
    fetchJSON('/api/sheets'),
    fetchJSON('/api/by-source'),
  ]);

  state.summary = summary;
  state.rows = data.data;
  window.__ALL_ROWS__ = data.data;
  state.columns = data.columns;
  state.files = files;
  state.sheets = sheets;

  renderKpis(summary);
  renderSummary(summary);
  renderFiles(files);
  renderSheets(sheets);
  paginate();

  drawBarChart('sourceChart', bySource.slice(0, 12), 'source_file', 'row_count');
  drawBarChart('sheetChart', sheets.slice(0, 12), 'source_sheet', 'rows');

  return refreshResult;
}

function fmt(value) {
  if (value === null || value === undefined || value === '') return '—';
  if (typeof value === 'number') return Number.isInteger(value) ? String(value) : value.toFixed(2);
  return String(value);
}

function renderKpis(summary) {
  const items = [
    ['Fichiers Excel', summary.total_files],
    ['Feuilles détectées', summary.total_sheets],
    ['Lignes totales', summary.total_rows],
    ['Colonnes', summary.columns.length],
    ['Doublons', summary.duplicates_detected],
  ];
  document.getElementById('kpiGrid').innerHTML = items.map(([label, value]) => `
    <div class="kpi">
      <div class="label">${label}</div>
      <div class="value">${fmt(value)}</div>
    </div>
  `).join('');
}

function renderSummary(summary) {
  document.getElementById('loadedAt').textContent = `Chargé: ${summary.loaded_at}`;
  document.getElementById('summaryBox').textContent = JSON.stringify({
    total_rows: summary.total_rows,
    total_files: summary.total_files,
    total_sheets: summary.total_sheets,
    columns: summary.columns,
  }, null, 2);
  document.getElementById('missingBox').innerHTML = Object.entries(summary.missing_values_by_column)
    .map(([k, v]) => `<div class="item"><span>${k}</span><strong>${v}</strong></div>`)
    .join('');
  document.getElementById('duplicateBox').innerHTML = `<div class="item"><span>Doublons détectés</span><strong>${summary.duplicates_detected}</strong></div>`;
}

function renderFiles(files) {
  document.getElementById('filesBox').innerHTML = `<div class="list">${
    files.map(f => `<div class="item"><span>${f.file_name}</span><strong>${f.status}${f.sheet_count !== undefined ? ` · ${f.sheet_count}` : ''}</strong></div>`).join('')
  }</div>`;
}

function renderSheets(sheets) {
  document.getElementById('sheetsBox').innerHTML = `<div class="list">${
    sheets.map(s => `<div class="item"><span>${s.source_file} / ${s.source_sheet}</span><strong>${s.rows} lignes</strong></div>`).join('')
  }</div>`;
}

function renderTable(rows) {
  const tableHead = document.getElementById('tableHead');
  const tableBody = document.getElementById('tableBody');
  const columns = state.columns;
  tableHead.innerHTML = `<tr>${columns.map(c => `<th>${c}</th>`).join('')}</tr>`;
  tableBody.innerHTML = rows.map(row => `<tr>${columns.map(c => `<td>${fmt(row[c])}</td>`).join('')}</tr>`).join('');
  const totalPages = Math.max(1, Math.ceil(state.rows.length / state.pageSize));
  document.getElementById('pageInfo').textContent = `Page ${state.page} / ${totalPages} (${state.rows.length} lignes)`;
}

function paginate() {
  const start = (state.page - 1) * state.pageSize;
  const rows = state.rows.slice(start, start + state.pageSize);
  renderTable(rows);
}

function drawBarChart(canvasId, items, labelKey, valueKey) {
  const canvas = document.getElementById(canvasId);
  const ctx = canvas.getContext('2d');
  const dpr = window.devicePixelRatio || 1;
  const width = canvas.clientWidth || 900;
  const height = 260;
  canvas.width = width * dpr;
  canvas.height = height * dpr;
  ctx.scale(dpr, dpr);
  ctx.clearRect(0, 0, width, height);

  const pad = 20;
  const chartW = width - pad * 2;
  const chartH = height - pad * 2;
  const max = Math.max(1, ...items.map(i => Number(i[valueKey]) || 0));
  const barW = chartW / Math.max(items.length, 1);

  ctx.fillStyle = '#94a3b8';
  ctx.font = '12px Segoe UI';
  items.forEach((item, index) => {
    const val = Number(item[valueKey]) || 0;
    const h = (val / max) * (chartH - 28);
    const x = pad + index * barW + 10;
    const y = pad + chartH - h;
    ctx.fillStyle = '#38bdf8';
    ctx.fillRect(x, y, Math.max(8, barW - 20), h);
    ctx.fillStyle = '#e5e7eb';
    ctx.save();
    ctx.translate(x, height - 8);
    ctx.rotate(-Math.PI / 6);
    ctx.fillText(String(item[labelKey]).slice(0, 16), 0, 0);
    ctx.restore();
  });
}

async function loadTop() {
  const column = document.getElementById('topColumn').value.trim();
  const limit = document.getElementById('topLimit').value || 10;
  if (!column) return;
  const payload = await fetchJSON(`/api/top?column=${encodeURIComponent(column)}&limit=${encodeURIComponent(limit)}`);
  document.getElementById('topMeta').textContent = payload.column;
  document.getElementById('topBox').innerHTML = `<div class="list">${
    payload.items.map(item => `<div class="item"><span>${fmt(item.value)}</span><strong>${item.count}</strong></div>`).join('')
  }</div>`;
}

async function loadNumeric() {
  const column = document.getElementById('numericColumn').value.trim();
  if (!column) return;
  const payload = await fetchJSON(`/api/numeric-stats?column=${encodeURIComponent(column)}`);
  document.getElementById('numericMeta').textContent = payload.error ? payload.error : payload.column;
  document.getElementById('numericBox').textContent = payload.error
    ? payload.error
    : JSON.stringify(payload, null, 2);
}

async function loadDates() {
  const column = document.getElementById('dateColumn').value.trim();
  if (!column) return;
  const payload = await fetchJSON(`/api/date-stats?date_column=${encodeURIComponent(column)}`);
  document.getElementById('numericBox').textContent = JSON.stringify(payload, null, 2);
}

async function loadFiltered() {
  const column = document.getElementById('filterColumn').value.trim();
  const value = document.getElementById('filterValue').value.trim();
  if (!column) return;
  const payload = await fetchJSON(`/api/filter?column=${encodeURIComponent(column)}&value=${encodeURIComponent(value)}`);
  state.rows = payload.data;
  state.page = 1;
  paginate();
}

async function searchLive() {
  const q = document.getElementById('searchInput').value.trim();
  if (!q) {
    state.rows = window.__ALL_ROWS__;
    state.page = 1;
    paginate();
    return;
  }
  const payload = await fetchJSON(`/api/search?q=${encodeURIComponent(q)}`);
  state.rows = payload.data;
  state.page = 1;
  paginate();
}

async function boot() {
  await refreshDashboard();
}

document.getElementById('applyFilter').addEventListener('click', loadFiltered);
document.getElementById('loadTop').addEventListener('click', loadTop);
document.getElementById('loadNumeric').addEventListener('click', loadNumeric);
document.getElementById('loadDates').addEventListener('click', loadDates);
document.getElementById('refreshButton').addEventListener('click', () => {
  refreshDashboard().catch(err => {
    console.error(err);
    alert(`Refresh failed: ${err.message}`);
  });
});
document.getElementById('prevPage').addEventListener('click', () => {
  state.page = Math.max(1, state.page - 1);
  paginate();
});
document.getElementById('nextPage').addEventListener('click', () => {
  const totalPages = Math.max(1, Math.ceil(state.rows.length / state.pageSize));
  state.page = Math.min(totalPages, state.page + 1);
  paginate();
});
document.getElementById('searchInput').addEventListener('input', debounce(searchLive, 250));

function debounce(fn, delay) {
  let timer;
  return (...args) => {
    clearTimeout(timer);
    timer = setTimeout(() => fn(...args), delay);
  };
}

boot().catch(err => {
  console.error(err);
  document.body.insertAdjacentHTML('afterbegin', `<pre style="padding:20px;color:#fca5a5;">${err.message}</pre>`);
});
