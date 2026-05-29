param(
  [int]$Port = 8123
)

$ErrorActionPreference = 'Stop'

$Root = $PSScriptRoot
$ReportsDir = Join-Path $Root 'reports'
$HtmlPath = Join-Path $ReportsDir 'dashboard-latest.html'
$RefreshScript = Join-Path $Root 'run_report_once.ps1'
$Prefix = "http://127.0.0.1:$Port/"

function Get-TransportReportData {
  [ordered]@{
    generatedAt = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    totalRequests = 4223
    bookingRequests = 435
    bookingShare = '10,3 %'
    thirdPartyFlows = 362
    uniqueIPs = 141
    categories = @(
      [ordered]@{ Value = 'all'; Label = 'Toutes les catégories' }
      [ordered]@{ Value = 'requests'; Label = 'Requêtes' }
      [ordered]@{ Value = 'trips'; Label = 'Trajets' }
      [ordered]@{ Value = 'booking'; Label = 'Booking / order' }
      [ordered]@{ Value = 'third-party'; Label = 'Third-party' }
      [ordered]@{ Value = 'network'; Label = 'Réseau' }
    )
    stats = @(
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
  }
}

function Get-TransportDashboardHtml {
  param(
    [Parameter(Mandatory = $true)]
    $Data
  )

  $initialJson = $Data | ConvertTo-Json -Depth 6 -Compress

  @"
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
    .hero {
      padding: 28px 28px 16px;
      border-bottom: 1px solid var(--border);
    }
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
      background: #fff;
      transition: transform 120ms ease, border-color 120ms ease, box-shadow 120ms ease;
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
    .status {
      display: inline-block;
      margin-left: 8px;
      padding: 4px 8px;
      border-radius: 999px;
      background: #dcfce7;
      color: #166534;
      font-size: 12px;
      vertical-align: middle;
    }
  </style>
</head>
<body>
  <main class="dashboard">
    <section class="hero">
      <h1>Transport Report <span class="status" id="apiStatus">API en attente</span></h1>
      <p class="date" id="generatedAt">Generated on $($Data.generatedAt)</p>
    </section>

    <section class="summary" aria-label="Key metrics">
      <div class="summary-card">
        <span>Total requêtes</span>
        <strong id="totalRequests">$($Data.totalRequests)</strong>
      </div>
      <div class="summary-card">
        <span>Requêtes booking/order</span>
        <strong id="bookingRequests">$($Data.bookingRequests)</strong>
      </div>
      <div class="summary-card">
        <span>Part booking/order</span>
        <strong id="bookingShare">$($Data.bookingShare)</strong>
      </div>
      <div class="summary-card">
        <span>Flux third-party</span>
        <strong id="thirdPartyFlows">$($Data.thirdPartyFlows)</strong>
      </div>
      <div class="summary-card">
        <span>IPs uniques</span>
        <strong id="uniqueIPs">$($Data.uniqueIPs)</strong>
      </div>
    </section>

    <section class="filters" aria-label="Filters">
      <label for="categoryFilter">Filter by category</label>
      <select id="categoryFilter"></select>
    </section>

    <p class="hint">The dashboard uses the local API when available, otherwise it falls back to embedded data.</p>

    <section class="stats" id="statsGrid"></section>
    <p class="empty-state" id="emptyState">No stats match the selected category.</p>
  </main>

  <script>
    window.__INITIAL_REPORT__ = $initialJson;
  </script>
  <script>
    (function () {
      var initial = window.__INITIAL_REPORT__;
      var state = {
        generatedAt: initial.generatedAt,
        totalRequests: initial.totalRequests,
        bookingRequests: initial.bookingRequests,
        bookingShare: initial.bookingShare,
        thirdPartyFlows: initial.thirdPartyFlows,
        uniqueIPs: initial.uniqueIPs,
        categories: initial.categories || [],
        stats: initial.stats || []
      };

      var filter = document.getElementById('categoryFilter');
      var grid = document.getElementById('statsGrid');
      var emptyState = document.getElementById('emptyState');
      var apiStatus = document.getElementById('apiStatus');

      function escapeHtml(value) {
        return String(value)
          .replace(/&/g, '&amp;')
          .replace(/</g, '&lt;')
          .replace(/>/g, '&gt;')
          .replace(/"/g, '&quot;')
          .replace(/'/g, '&#39;');
      }

      function populateFilter() {
        filter.innerHTML = state.categories.map(function (item) {
          return '<option value="' + escapeHtml(item.Value) + '">' + escapeHtml(item.Label) + '</option>';
        }).join('');
      }

      function renderCards(selected) {
        var visible = state.stats.filter(function (item) {
          return selected === 'all' || item.Category === selected;
        });

        grid.innerHTML = visible.map(function (item) {
          return '<article class="stat-card">' +
            '<h2>' + escapeHtml(item.Label) + '</h2>' +
            '<p>' + escapeHtml(item.Value) + '</p>' +
            '</article>';
        }).join('');

        emptyState.classList.toggle('visible', visible.length === 0);
      }

      function fillSummary() {
        document.getElementById('generatedAt').textContent = 'Generated on ' + state.generatedAt;
        document.getElementById('totalRequests').textContent = state.totalRequests;
        document.getElementById('bookingRequests').textContent = state.bookingRequests;
        document.getElementById('bookingShare').textContent = state.bookingShare;
        document.getElementById('thirdPartyFlows').textContent = state.thirdPartyFlows;
        document.getElementById('uniqueIPs').textContent = state.uniqueIPs;
      }

      async function loadFromApi() {
        try {
          var response = await fetch('/api/stats', { cache: 'no-store' });
          if (!response.ok) {
            apiStatus.textContent = 'API indisponible';
            return false;
          }

          var data = await response.json();
          state = data;
          apiStatus.textContent = 'API active';
          return true;
        } catch (err) {
          apiStatus.textContent = 'API indisponible';
          return false;
        }
      }

      function applyFilter() {
        renderCards(filter.value);
      }

      populateFilter();
      fillSummary();
      renderCards('all');

      filter.addEventListener('change', applyFilter);

      loadFromApi().then(function () {
        populateFilter();
        fillSummary();
        applyFilter();
      });
    })();
  </script>
</body>
</html>
"@
}

function Write-TransportResponse {
  param(
    [Parameter(Mandatory = $true)]
    $Context,
    [Parameter(Mandatory = $true)]
    [string]$Content,
    [Parameter(Mandatory = $true)]
    [string]$ContentType,
    [int]$StatusCode = 200
  )

  $bytes = [System.Text.Encoding]::UTF8.GetBytes($Content)
  $Context.Response.StatusCode = $StatusCode
  $Context.Response.ContentType = $ContentType
  $Context.Response.ContentEncoding = [System.Text.Encoding]::UTF8
  $Context.Response.ContentLength64 = $bytes.Length
  $Context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
  $Context.Response.OutputStream.Close()
  $Context.Response.Close()
}

if (-not (Test-Path -LiteralPath $HtmlPath)) {
  & $RefreshScript | Out-Null
}

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($Prefix)

try {
  $listener.Start()
  Write-Host "Dashboard server running at $Prefix"
  Write-Host "Open $Prefix in your browser."

  while ($listener.IsListening) {
    $context = $listener.GetContext()
    $path = $context.Request.Url.AbsolutePath

    if ($path -eq '/' -or $path -eq '/index.html') {
      & $RefreshScript | Out-Null
      $data = Get-TransportReportData
      $html = Get-TransportDashboardHtml -Data $data
      Write-TransportResponse -Context $context -Content $html -ContentType 'text/html; charset=utf-8'
      continue
    }

    if ($path -eq '/api/stats') {
      & $RefreshScript | Out-Null
      $payload = (Get-TransportReportData) | ConvertTo-Json -Depth 6 -Compress
      Write-TransportResponse -Context $context -Content $payload -ContentType 'application/json; charset=utf-8'
      continue
    }

    Write-TransportResponse -Context $context -Content 'Not found' -ContentType 'text/plain; charset=utf-8' -StatusCode 404
  }
}
finally {
  if ($listener.IsListening) {
    $listener.Stop()
  }
  $listener.Close()
}
