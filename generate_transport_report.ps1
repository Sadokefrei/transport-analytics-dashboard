# Generates the transport dashboard HTML and CSV summary.
# The dashboard can load data from the local API or fall back to embedded initial data.

$OutputDir = Join-Path $PSScriptRoot 'reports'
$OutputHtml = Join-Path $OutputDir 'dashboard-latest.html'
$OutputCsv = Join-Path $OutputDir 'stats-latest.csv'
$GeneratedAt = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$Stats = @(
  [ordered]@{ Category = 'requests'; Label = 'Total requêtes'; Value = 4223 }
  [ordered]@{ Category = 'requests'; Label = 'Début période requêtes'; Value = '2026-01-02 17:24' }
  [ordered]@{ Category = 'requests'; Label = 'Fin période requêtes'; Value = '2026-04-21 13:25' }
  [ordered]@{ Category = 'trips'; Label = 'Première date trajet'; Value = '2026-01-02 17:24' }
  [ordered]@{ Category = 'trips'; Label = 'Dernière date trajet'; Value = '2027-02-19 16:40' }
  [ordered]@{ Category = 'booking'; Label = 'Requêtes booking/order'; Value = 435 }
  [ordered]@{ Category = 'booking'; Label = 'Part booking/order'; Value = '10,3 %' }
  [ordered]@{ Category = 'third-party'; Label = 'Flux third-party'; Value = 362 }
  [ordered]@{ Category = 'network'; Label = 'IPs uniques'; Value = 141 }
)

$Categories = @(
  [ordered]@{ Value = 'all'; Label = 'Toutes les catégories' }
  [ordered]@{ Value = 'requests'; Label = 'Requêtes' }
  [ordered]@{ Value = 'trips'; Label = 'Trajets' }
  [ordered]@{ Value = 'booking'; Label = 'Booking / order' }
  [ordered]@{ Value = 'third-party'; Label = 'Third-party' }
  [ordered]@{ Value = 'network'; Label = 'Réseau' }
)

$Summary = [ordered]@{
  generatedAt = $GeneratedAt
  totalRequests = 4223
  bookingRequests = 435
  bookingShare = '10,3 %'
  thirdPartyFlows = 362
  uniqueIPs = 141
  categories = $Categories
  stats = $Stats
}

$Stats | Select-Object Category, Label, Value | ConvertTo-Csv -NoTypeInformation |
  Set-Content -LiteralPath $OutputCsv -Encoding UTF8

$InitialJson = $Summary | ConvertTo-Json -Depth 6 -Compress

$html = @"
<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Transport Report</title>
  <style>
    :root {
      color-scheme: light;
      --bg: #f3f4f6;
      --panel: #ffffff;
      --panel-soft: #f9fafb;
      --text: #111827;
      --muted: #6b7280;
      --border: #e5e7eb;
      --accent: #0f766e;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: Arial, sans-serif;
      background: linear-gradient(180deg, #eef2ff 0%, var(--bg) 100%);
      color: var(--text);
      padding: 32px;
    }
    .dashboard {
      max-width: 1100px;
      margin: 0 auto;
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 16px;
      box-shadow: 0 12px 40px rgba(15, 23, 42, 0.08);
      overflow: hidden;
    }
    .hero { padding: 28px 28px 16px; border-bottom: 1px solid var(--border); }
    h1 { margin: 0 0 10px; font-size: 32px; }
    .date { margin: 0; color: var(--muted); }
    .summary, .stats {
      display: grid;
      gap: 16px;
      padding-left: 28px;
      padding-right: 28px;
    }
    .summary {
      padding-top: 20px;
      grid-template-columns: repeat(auto-fit, minmax(180px, 1fr));
    }
    .summary-card, .stat-card {
      border: 1px solid var(--border);
      border-radius: 14px;
      background: var(--panel-soft);
    }
    .summary-card { padding: 16px; }
    .summary-card span {
      display: block;
      font-size: 12px;
      text-transform: uppercase;
      letter-spacing: 0.08em;
      color: var(--muted);
      margin-bottom: 8px;
    }
    .summary-card strong { font-size: 24px; line-height: 1.1; }
    .filters {
      display: flex;
      flex-wrap: wrap;
      gap: 12px;
      align-items: center;
      padding: 16px 28px 0;
    }
    .filters label { font-weight: 700; color: var(--muted); font-size: 14px; }
    .filters select {
      min-width: 220px;
      padding: 10px 12px;
      border-radius: 10px;
      border: 1px solid var(--border);
      background: #fff;
      color: var(--text);
      font: inherit;
    }
    .stats {
      grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
      padding-top: 20px;
      padding-bottom: 28px;
    }
    .stat-card {
      padding: 18px;
      transition: transform 120ms ease, border-color 120ms ease, box-shadow 120ms ease;
      background: #fff;
    }
    .stat-card:hover {
      transform: translateY(-2px);
      border-color: #b7c5d1;
      box-shadow: 0 8px 24px rgba(15, 23, 42, 0.08);
    }
    .stat-card h2 { font-size: 14px; margin: 0 0 10px; color: var(--muted); }
    .stat-card p { font-size: 28px; font-weight: 700; margin: 0; color: var(--accent); }
    .hidden { display: none; }
    .empty-state {
      display: none;
      margin: 0 28px 28px;
      padding: 18px;
      border: 1px dashed var(--border);
      border-radius: 14px;
      color: var(--muted);
      background: #fafafa;
    }
    .empty-state.visible { display: block; }
    .hint { margin: 12px 28px 0; color: var(--muted); font-size: 13px; }
  </style>
</head>
<body>
  <main class="dashboard">
    <section class="hero">
      <h1>Transport Report</h1>
      <p class="date" id="generatedAt">Generated on $GeneratedAt</p>
    </section>

    <section class="summary" aria-label="Key metrics">
      <div class="summary-card"><span>Total requêtes</span><strong id="totalRequests">4223</strong></div>
      <div class="summary-card"><span>Requêtes booking/order</span><strong id="bookingRequests">435</strong></div>
      <div class="summary-card"><span>Part booking/order</span><strong id="bookingShare">10,3 %</strong></div>
      <div class="summary-card"><span>Flux third-party</span><strong id="thirdPartyFlows">362</strong></div>
      <div class="summary-card"><span>IPs uniques</span><strong id="uniqueIPs">141</strong></div>
    </section>

    <section class="filters" aria-label="Filters">
      <label for="categoryFilter">Filter by category</label>
      <select id="categoryFilter"></select>
    </section>

    <p class="hint">The dashboard will use the local API when available, otherwise it falls back to embedded data.</p>

    <section class="stats" id="statsGrid"></section>
    <p class="empty-state" id="emptyState">No stats match the selected category.</p>
  </main>

  <script>
    window.__INITIAL_REPORT__ = $InitialJson;
  </script>
  <script>
    (function () {
      var initial = window.__INITIAL_REPORT__;
      var state = { stats: initial.stats || [], categories: initial.categories || [] };
      var filter = document.getElementById('categoryFilter');
      var grid = document.getElementById('statsGrid');
      var emptyState = document.getElementById('emptyState');

      function escapeHtml(value) {
        return String(value)
          .replace(/&/g, '&amp;')
          .replace(/</g, '&lt;')
          .replace(/>/g, '&gt;')
          .replace(/"/g, '&quot;')
          .replace(/'/g, '&#39;');
      }

      function renderCards(selected) {
        var visible = state.stats.filter(function (item) {
          return selected === 'all' || item.Category === selected;
        });

        grid.innerHTML = visible.map(function (item) {
          return '<article class="stat-card" data-category="' + escapeHtml(item.Category) + '">' +
            '<h2>' + escapeHtml(item.Label) + '</h2>' +
            '<p>' + escapeHtml(item.Value) + '</p>' +
            '</article>';
        }).join('');

        emptyState.classList.toggle('visible', visible.length === 0);
      }

      function populateFilter() {
        filter.innerHTML = state.categories.map(function (item) {
          return '<option value="' + escapeHtml(item.Value) + '">' + escapeHtml(item.Label) + '</option>';
        }).join('');
      }

      function applyFilter() {
        renderCards(filter.value);
      }

      async function loadFromApi() {
        try {
          var response = await fetch('./api/stats');
          if (!response.ok) {
            return false;
          }
          var data = await response.json();
          state = data;
          return true;
        } catch (err) {
          return false;
        }
      }

      function fillSummary(data) {
        document.getElementById('generatedAt').textContent = 'Generated on ' + data.generatedAt;
        document.getElementById('totalRequests').textContent = data.totalRequests;
        document.getElementById('bookingRequests').textContent = data.bookingRequests;
        document.getElementById('bookingShare').textContent = data.bookingShare;
        document.getElementById('thirdPartyFlows').textContent = data.thirdPartyFlows;
        document.getElementById('uniqueIPs').textContent = data.uniqueIPs;
      }

      populateFilter();
      filter.addEventListener('change', applyFilter);

      loadFromApi().then(function () {
        populateFilter();
        fillSummary(state);
        applyFilter();
      });
    })();
  </script>
</body>
</html>
"@

Set-Content -LiteralPath $OutputHtml -Value $html -Encoding UTF8
Write-Host "Report generated: $OutputHtml"
Write-Host "Stats CSV generated: $OutputCsv"
