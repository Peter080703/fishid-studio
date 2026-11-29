const BLOCKED_BOT_RE =
  /(ahrefsbot|semrushbot|dotbot|mj12bot|blexbot|bytespider|gptbot|chatgpt-user|ccbot|claudebot|anthropic-ai|petalbot|dataforseobot|yandexbot|baiduspider|sogou|scrapy|zgrab|censys|shodan|masscan|nmap|nikto|sqlmap|nuclei|httpx|go-http-client|python-requests|python-urllib|aiohttp|libwww-perl|apache-httpclient|curl\/|wget\/|headlesschrome|phantomjs)/i;

const SCANNER_PATH_RE =
  /^\/(\.env|\.git|\.svn|\.hg|wp-admin|wp-login|wp-content|wp-includes|xmlrpc\.php|phpmyadmin|pma|cgi-bin|actuator|vendor\/phpunit|config\.|backup|shell|eval-stdin)|\.(php|asp|aspx|jsp|cgi|sql|bak|old|orig|ini|log)$/i;

const ROBOTS_TXT = "User-agent: *\nDisallow: /\n";

function getBrtHour(now = new Date()) {
  // Horário de Brasília (UTC-3 fixo, sem horário de verão)
  return (now.getUTCHours() + 21) % 24;
}

function isInSleepWindow(hour, startHour, endHour) {
  if (startHour === endHour) return false;
  if (startHour > endHour) {
    return hour >= startHour || hour < endHour;
  }
  return hour >= startHour && hour < endHour;
}

function sleepPageHtml(startHour, endHour) {
  const s = String(startHour).padStart(2, "0");
  const e = String(endHour).padStart(2, "0");
  return `<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<meta name="robots" content="noindex, nofollow, noarchive, nosnippet" />
<title>FishID Studio — Modo de Economia Noturna</title>
<style>
  body {
    margin: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    background: linear-gradient(135deg, #062138 0%, #0A385C 60%, #0E5A8A 100%);
    color: #F8FAFC; min-height: 100vh; display: flex; align-items: center; justify-content: center;
    padding: 24px; box-sizing: border-box;
  }
  .card {
    background: rgba(255, 255, 255, 0.97); color: #0F172A; border-radius: 16px;
    max-width: 480px; width: 100%; padding: 32px 28px; text-align: center;
    box-shadow: 0 20px 50px rgba(0, 0, 0, 0.28);
  }
  .badge {
    display: inline-block; background: #E0F2FE; color: #0369A1; font-weight: 600;
    font-size: 12px; padding: 5px 12px; border-radius: 999px; margin-bottom: 14px;
  }
  h1 { margin: 0 0 10px; font-size: 22px; color: #0A385C; }
  p { margin: 0 0 12px; font-size: 14px; line-height: 1.55; color: #475569; }
</style>
</head>
<body>
  <div class="card">
    <div class="badge">FishID Studio · Economia de Nuvem</div>
    <h1>Modo de economia noturna</h1>
    <p>O <strong>FishID Studio</strong> permanece pausado automaticamente entre <strong>${s}h00 e ${e}h00 (horário de Brasília)</strong> para reduzir custos na nuvem.</p>
    <p>O acesso volta ao ar automaticamente às <strong>${e}h00 BRT</strong>.</p>
  </div>
</body>
</html>`;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname;
    const ua = request.headers.get("user-agent") || "";

    // 1. Serve /robots.txt na borda do Cloudflare (sem acordar a Azure)
    if (path === "/robots.txt") {
      return new Response(ROBOTS_TXT, {
        status: 200,
        headers: {
          "content-type": "text/plain; charset=utf-8",
          "cache-control": "public, max-age=86400",
          "x-robots-tag": "noindex, nofollow",
          "x-edge-protection": "cloudflare-worker",
        },
      });
    }

    // 2. Bloqueia varreduras de vulnerabilidades na borda (sem acordar a Azure)
    if (SCANNER_PATH_RE.test(path)) {
      console.log(JSON.stringify({ event: "blocked_scanner_path", path }));
      return new Response("Forbidden", {
        status: 403,
        headers: {
          "x-robots-tag": "noindex, nofollow",
          "x-edge-protection": "cloudflare-worker",
        },
      });
    }

    // 3. Bloqueia bots, crawlers e User-Agent vazio na borda (sem acordar a Azure)
    if (path !== "/_stcore/health" && (!ua.trim() || BLOCKED_BOT_RE.test(ua))) {
      console.log(JSON.stringify({ event: "blocked_bot_ua", path, ua: ua.slice(0, 80) }));
      return new Response("Forbidden", {
        status: 403,
        headers: {
          "x-robots-tag": "noindex, nofollow",
          "x-edge-protection": "cloudflare-worker",
        },
      });
    }

    // 4. Janela noturna (22h00-07h59 BRT): exibe página amigável sem tocar na Azure
    const startHour = Number(env.SLEEP_START_HOUR_BRT ?? "22");
    const endHour = Number(env.SLEEP_END_HOUR_BRT ?? "8");
    const brtHour = getBrtHour();
    if (isInSleepWindow(brtHour, startHour, endHour)) {
      return new Response(sleepPageHtml(startHour, endHour), {
        status: 503,
        headers: {
          "content-type": "text/html; charset=utf-8",
          "cache-control": "no-store",
          "x-robots-tag": "noindex, nofollow, noarchive, nosnippet",
          "x-edge-protection": "cloudflare-worker",
        },
      });
    }

    // 5. Proxy transparente HTTP + WebSocket para o Azure Container App
    const originHost = env.ORIGIN_HOST;
    const targetUrl = new URL(request.url);
    targetUrl.hostname = originHost;
    targetUrl.protocol = "https:";

    const isWebSocket = (request.headers.get("upgrade") || "").toLowerCase() === "websocket";
    if (isWebSocket) {
      return fetch(targetUrl.toString(), request);
    }

    const upstreamReq = new Request(targetUrl.toString(), request);
    const upstreamResp = await fetch(upstreamReq);

    const headers = new Headers(upstreamResp.headers);
    headers.set("x-robots-tag", "noindex, nofollow, noarchive, nosnippet");
    headers.set("x-edge-protection", "cloudflare-worker");

    return new Response(upstreamResp.body, {
      status: upstreamResp.status,
      statusText: upstreamResp.statusText,
      headers,
    });
  },
};
