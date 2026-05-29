param(
  [int]$Port = 8125
)

$ErrorActionPreference = "Stop"
$Prefix = "http://127.0.0.1:$Port/"

function Get-TransportReportData {
  [ordered]@{
    generatedAt = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    totalRequests = 4223
    bookingRequests = 435
    bookingShare = "10,3 %"
    thirdPartyFlows = 362
    uniqueIPs = 141
    categories = @(
      [ordered]@{ Value = "all"; Label = "Toutes les catégories" }
      [ordered]@{ Value = "requests"; Label = "Requêtes" }
      [ordered]@{ Value = "trips"; Label = "Trajets" }
      [ordered]@{ Value = "booking"; Label = "Booking / order" }
      [ordered]@{ Value = "third-party"; Label = "Third-party" }
      [ordered]@{ Value = "network"; Label = "Réseau" }
    )
    stats = @(
      [ordered]@{ Category = "requests"; Label = "Total requêtes"; Value = 4223 }
      [ordered]@{ Category = "requests"; Label = "Début période requêtes"; Value = "2026-01-02 17:24" }
      [ordered]@{ Category = "requests"; Label = "Fin période requêtes"; Value = "2026-04-21 13:25" }
      [ordered]@{ Category = "trips"; Label = "Première date trajet"; Value = "2026-01-02 17:24" }
      [ordered]@{ Category = "trips"; Label = "Dernière date trajet"; Value = "2027-02-19 16:40" }
      [ordered]@{ Category = "booking"; Label = "Requêtes booking/order"; Value = 435 }
      [ordered]@{ Category = "booking"; Label = "Part booking/order"; Value = "10,3 %" }
      [ordered]@{ Category = "third-party"; Label = "Flux third-party"; Value = 362 }
      [ordered]@{ Category = "network"; Label = "IPs uniques"; Value = 141 }
    )
  }
}

function Get-DashboardHtml {
  $json = Get-TransportReportData | ConvertTo-Json -Depth 6 -Compress

@"
<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8">
  <title>Dashboard transport</title>
  <style>
    body { font-family: Arial, sans-serif; background:#f3f4f6; padding:40px; color:#111827; }
    .box { max-width:1100px; margin:auto; background:white; padding:28px; border-radius:16px; box-shadow:0 10px 30px rgba(0,0,0,.08); }
    h1 { margin-top:0; }
    .status { background:#dcfce7; color:#166534; padding:5px 10px; border-radius:999px; font-size:13px; }
    .grid { display:grid; grid-template-columns:repeat(auto-fit,minmax(190px,1fr)); gap:16px; margin:24px 0; }
    .card { background:#f9fafb; border:1px solid #e5e7eb; padding:18px; border-radius:14px; }
    .card span { display:block; color:#6b7280; font-size:13px; margin-bottom:8px; }
    .card strong { font-size:26px; }
    select { padding:10px; border-radius:10px; border:1px solid #d1d5db; margin-bottom:20px; }
  </style>
</head>
<body>
  <main class="box">
    <h1>Dashboard transport <span class="status" id="apiStatus">API active</span></h1>
    <p id="generatedAt"></p>

    <section class="grid">
      <div class="card"><span>Total requêtes</span><strong id="totalRequests"></strong></div>
      <div class="card"><span>Booking/order</span><strong id="bookingRequests"></strong></div>
      <div class="card"><span>Part booking</span><strong id="bookingShare"></strong></div>
      <div class="card"><span>Third-party</span><strong id="thirdPartyFlows"></strong></div>
      <div class="card"><span>IPs uniques</span><strong id="uniqueIPs"></strong></div>
    </section>

    <label>Filtrer par catégorie : </label>
    <select id="categoryFilter"></select>

    <section class="grid" id="statsGrid"></section>
  </main>

  <script>
    let state = $json;

    async function loadData() {
      try {
        const res = await fetch('/api/stats', { cache: 'no-store' });
        state = await res.json();
        document.getElementById('apiStatus').textContent = 'API active';
      } catch(e) {
        document.getElementById('apiStatus').textContent = 'Fallback';
      }
      render();
    }

    function render() {
      document.getElementById('generatedAt').textContent = 'Generated on ' + state.generatedAt;
      document.getElementById('totalRequests').textContent = state.totalRequests;
      document.getElementById('bookingRequests').textContent = state.bookingRequests;
      document.getElementById('bookingShare').textContent = state.bookingShare;
      document.getElementById('thirdPartyFlows').textContent = state.thirdPartyFlows;
      document.getElementById('uniqueIPs').textContent = state.uniqueIPs;

      const filter = document.getElementById('categoryFilter');
      filter.innerHTML = state.categories.map(c => `<option value="\${c.Value}">\${c.Label}</option>`).join('');
      filter.onchange = () => renderStats(filter.value);
      renderStats('all');
    }

    function renderStats(category) {
      const stats = state.stats.filter(s => category === 'all' || s.Category === category);
      document.getElementById('statsGrid').innerHTML = stats.map(s =>
        `<div class="card"><span>\${s.Label}</span><strong>\${s.Value}</strong></div>`
      ).join('');
    }

    loadData();
  </script>
</body>
</html>
"@
}

function Send-Response {
  param($Context, [string]$Content, [string]$Type)

  $bytes = [System.Text.Encoding]::UTF8.GetPreamble() + [System.Text.Encoding]::UTF8.GetBytes($Content)
  $Context.Response.StatusCode = 200
  $Context.Response.ContentType = $Type
  $Context.Response.ContentLength64 = $bytes.Length
  $Context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
  $Context.Response.OutputStream.Close()
  $Context.Response.Close()
}

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($Prefix)
$listener.Start()

Write-Host "Dashboard server running at $Prefix"
Write-Host "API available at $Prefix`api/stats"

try {
  while ($listener.IsListening) {
    $context = $listener.GetContext()
    $path = $context.Request.Url.AbsolutePath

    if ($path -eq "/api/stats") {
      $json = Get-TransportReportData | ConvertTo-Json -Depth 6
      Send-Response $context $json "application/json; charset=utf-8"
      continue
    }

    if ($path -eq "/" -or $path -eq "/index.html") {
      $html = Get-DashboardHtml
      Send-Response $context $html "text/html; charset=utf-8"
      continue
    }

    Send-Response $context "Not found" "text/plain; charset=utf-8"
  }
}
finally {
  if ($listener.IsListening) {
    $listener.Stop()
  }
  $listener.Close()
}