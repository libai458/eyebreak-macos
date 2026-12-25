import Foundation

enum PWAWebApp {
    static let manifestJSON = """
    {
      "name": "EyeBreak 护眼休息",
      "short_name": "护眼休息",
      "description": "与 Mac 实时同步的护眼监控与休息提醒",
      "start_url": "/",
      "display": "standalone",
      "orientation": "portrait",
      "background_color": "#0b1018",
      "theme_color": "#0b1018",
      "icons": [
        {
          "src": "/icon.png",
          "sizes": "512x512",
          "type": "image/png",
          "purpose": "any maskable"
        }
      ]
    }
    """

    static let serviceWorkerJS = """
    const CACHE_NAME = 'eyebreak-pwa-v1';
    self.addEventListener('install', (event) => {
      self.skipWaiting();
    });
    self.addEventListener('activate', (event) => {
      event.waitUntil(self.clients.claim());
    });
    self.addEventListener('fetch', (event) => {
      const url = new URL(event.request.url);
      if (url.pathname.startsWith('/api/') || url.pathname === '/ws') {
        return;
      }
      event.respondWith(
        fetch(event.request).catch(() => caches.match(event.request))
      );
    });
    """

    static let fallbackIconSVG = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256">
      <rect width="256" height="256" rx="56" fill="#e8eef5"/>
      <rect x="96" y="48" width="64" height="160" rx="16" fill="#18202c"/>
      <rect x="108" y="168" width="40" height="24" rx="5" fill="#46d6c7"/>
      <rect x="108" y="138" width="40" height="24" rx="5" fill="#5fe2dc"/>
      <rect x="108" y="108" width="40" height="24" rx="5" fill="#7becef"/>
      <rect x="108" y="78" width="40" height="24" rx="5" fill="#323b4a"/>
    </svg>
    """

    static let indexHTML = #"""
<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, viewport-fit=cover, user-scalable=no">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<meta name="apple-mobile-web-app-title" content="护眼休息">
<meta name="theme-color" content="#0b1018" media="(prefers-color-scheme: dark)">
<meta name="theme-color" content="#f2f5f9" media="(prefers-color-scheme: light)">
<link rel="manifest" href="/manifest.json">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<title>EyeBreak 护眼休息</title>
<style>
  :root {
    --bg: #f2f5f9;
    --card: rgba(255, 255, 255, 0.88);
    --card-border: rgba(15, 23, 42, 0.07);
    --text: #0f172a;
    --muted: #64748b;
    --accent: #0d9488;
    --accent-soft: rgba(13, 148, 136, 0.12);
    --warn: #f59e0b;
    --danger: #ef4444;
    --track: rgba(15, 23, 42, 0.08);
    --btn-bg: rgba(15, 23, 42, 0.06);
    --tab-bg: rgba(255, 255, 255, 0.82);
  }
  @media (prefers-color-scheme: dark) {
    :root {
      --bg: #0b1018;
      --card: rgba(21, 29, 41, 0.88);
      --card-border: rgba(255, 255, 255, 0.08);
      --text: #f1f5f9;
      --muted: #94a3b8;
      --accent: #2dd4bf;
      --accent-soft: rgba(45, 212, 191, 0.14);
      --warn: #fbbf24;
      --danger: #f87171;
      --track: rgba(255, 255, 255, 0.09);
      --btn-bg: rgba(255, 255, 255, 0.08);
      --tab-bg: rgba(15, 22, 34, 0.82);
    }
  }
  * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
  body {
    margin: 0;
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "PingFang SC", "Helvetica Neue", sans-serif;
    background: var(--bg);
    color: var(--text);
    min-height: 100vh;
    padding: calc(env(safe-area-inset-top) + 12px) 16px calc(env(safe-area-inset-bottom) + 90px);
    -webkit-font-smoothing: antialiased;
  }
  .topbar {
    display: flex;
    align-items: center;
    justify-content: space-between;
    margin-bottom: 16px;
  }
  .brand { display: flex; align-items: center; gap: 10px; }
  .brand img { width: 32px; height: 32px; border-radius: 8px; }
  .brand h1 { font-size: 19px; font-weight: 700; margin: 0; letter-spacing: -0.3px; }
  .brand span { font-size: 12px; color: var(--muted); display: block; }
  .conn-pill {
    display: inline-flex; align-items: center; gap: 6px;
    padding: 5px 10px; border-radius: 999px;
    font-size: 12px; font-weight: 500;
    background: var(--card); border: 1px solid var(--card-border);
  }
  .dot { width: 8px; height: 8px; border-radius: 50%; background: var(--muted); }
  .dot.online { background: #10b981; box-shadow: 0 0 8px rgba(16, 185, 129, 0.6); }
  .dot.offline { background: var(--danger); }

  .tab-panel { display: none; animation: fadeIn 0.2s ease; }
  .tab-panel.active { display: block; }
  @keyframes fadeIn { from { opacity: 0; transform: translateY(4px); } to { opacity: 1; transform: translateY(0); } }

  .card {
    background: var(--card);
    border: 1px solid var(--card-border);
    border-radius: 22px;
    padding: 18px;
    margin-bottom: 14px;
    backdrop-filter: blur(18px);
    -webkit-backdrop-filter: blur(18px);
  }
  .hero {
    display: flex; flex-direction: column; align-items: center;
    padding: 24px 16px 20px; text-align: center;
  }
  .phase-badge {
    display: inline-flex; align-items: center; gap: 6px;
    padding: 5px 14px; border-radius: 999px;
    font-size: 13px; font-weight: 600;
    background: var(--accent-soft); color: var(--accent);
    margin-bottom: 16px;
  }
  .phase-badge.breaking { background: rgba(239, 68, 68, 0.14); color: var(--danger); }
  .phase-badge.paused, .phase-badge.snoozed { background: rgba(245, 158, 11, 0.14); color: var(--warn); }

  .ring-wrap { position: relative; width: 230px; height: 230px; margin-bottom: 14px; }
  .ring-wrap svg { transform: rotate(-90deg); width: 230px; height: 230px; }
  .ring-center {
    position: absolute; inset: 0;
    display: flex; flex-direction: column; align-items: center; justify-content: center;
  }
  .ring-time {
    font-size: 46px; font-weight: 700; letter-spacing: -1px;
    font-variant-numeric: tabular-nums; line-height: 1.05;
  }
  .ring-sub { font-size: 13px; color: var(--muted); margin-top: 6px; }
  .hero-msg { font-size: 15px; font-weight: 600; margin: 4px 0 4px; }
  .hero-tip { font-size: 13px; color: var(--muted); margin: 0; }

  .actions-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; margin-top: 10px; }
  .btn {
    border: none; border-radius: 15px; padding: 13px 14px;
    font-size: 15px; font-weight: 600; cursor: pointer;
    color: var(--text); background: var(--btn-bg);
    transition: transform 0.12s ease, opacity 0.15s ease;
    display: flex; align-items: center; justify-content: center; gap: 6px;
  }
  .btn:active { transform: scale(0.97); opacity: 0.85; }
  .btn.primary { background: var(--accent); color: #042f2e; }
  .btn.danger { background: rgba(239, 68, 68, 0.15); color: var(--danger); }
  .btn.warn { background: rgba(245, 158, 11, 0.15); color: var(--warn); }
  .btn.full { grid-column: 1 / -1; }
  @media (prefers-color-scheme: light) { .btn.primary { color: #ffffff; } }

  .mini-stats { display: grid; grid-template-columns: repeat(3, 1fr); gap: 10px; }
  .kpi {
    background: var(--card); border: 1px solid var(--card-border);
    border-radius: 18px; padding: 14px 12px; text-align: center;
  }
  .kpi .val { font-size: 20px; font-weight: 700; font-variant-numeric: tabular-nums; }
  .kpi .lbl { font-size: 11px; color: var(--muted); margin-top: 4px; }

  .section-title { font-size: 14px; font-weight: 600; color: var(--muted); margin: 0 0 12px; display: flex; justify-content: space-between; align-items: center; }
  .chart-box { width: 100%; height: 150px; }

  .event-row {
    display: flex; align-items: center; justify-content: space-between;
    padding: 10px 0; border-bottom: 1px solid var(--card-border); font-size: 14px;
  }
  .event-row:last-child { border-bottom: none; padding-bottom: 0; }
  .tag { padding: 3px 8px; border-radius: 8px; font-size: 11px; font-weight: 600; }
  .tag.completed { background: rgba(16, 185, 129, 0.15); color: #10b981; }
  .tag.skipped { background: rgba(239, 68, 68, 0.15); color: var(--danger); }
  .tag.naturalRecovery { background: rgba(56, 189, 248, 0.15); color: #0ea5e9; }

  .field { margin-bottom: 14px; }
  .field:last-child { margin-bottom: 0; }
  .field label { display: flex; justify-content: space-between; font-size: 14px; font-weight: 500; margin-bottom: 6px; }
  .field label span { color: var(--accent); font-variant-numeric: tabular-nums; font-weight: 600; }
  .field input[type="range"] { width: 100%; accent-color: var(--accent); }
  .field input[type="text"], .field select {
    width: 100%; padding: 11px 12px; border-radius: 12px;
    border: 1px solid var(--card-border); background: var(--btn-bg);
    color: var(--text); font-size: 14px; outline: none;
  }
  .switch-row { display: flex; align-items: center; justify-content: space-between; padding: 8px 0; font-size: 14px; }
  .switch-row input[type="checkbox"] { width: 20px; height: 20px; accent-color: var(--accent); }

  .tabbar {
    position: fixed; left: 16px; right: 16px; bottom: calc(env(safe-area-inset-bottom) + 10px);
    display: grid; grid-template-columns: repeat(3, 1fr);
    background: var(--tab-bg); border: 1px solid var(--card-border);
    backdrop-filter: blur(24px); -webkit-backdrop-filter: blur(24px);
    border-radius: 22px; padding: 6px;
    box-shadow: 0 10px 30px rgba(0, 0, 0, 0.22);
  }
  .tabbtn {
    border: none; background: transparent; color: var(--muted);
    font-size: 12px; font-weight: 600; padding: 8px 6px; border-radius: 16px;
    display: flex; flex-direction: column; align-items: center; gap: 3px; cursor: pointer;
  }
  .tabbtn.active { background: var(--accent-soft); color: var(--accent); }
  .tabbtn svg { width: 20px; height: 20px; }

  .auth-overlay {
    position: fixed; inset: 0; background: var(--bg); z-index: 99;
    display: none; flex-direction: column; align-items: center; justify-content: center;
    padding: 24px; text-align: center;
  }
  .auth-overlay.show { display: flex; }
  .toast {
    position: fixed; top: calc(env(safe-area-inset-top) + 16px); left: 50%; transform: translateX(-50%);
    background: #10b981; color: #fff; padding: 8px 16px; border-radius: 999px;
    font-size: 13px; font-weight: 600; opacity: 0; pointer-events: none; transition: opacity 0.2s;
    z-index: 120;
  }
  .toast.show { opacity: 1; }
  .empty { text-align: center; color: var(--muted); font-size: 13px; padding: 16px 0; }
</style>
</head>
<body>
  <div class="toast" id="toast">已同步</div>

  <div class="auth-overlay" id="authOverlay">
    <div class="card" style="width: 100%; max-width: 340px;">
      <img src="/icon.png" alt="" style="width: 56px; height: 56px; border-radius: 14px; margin-bottom: 10px;">
      <h2 style="margin: 0 0 6px; font-size: 20px;">输入配对口令</h2>
      <p style="margin: 0 0 16px; font-size: 13px; color: var(--muted);">请重新扫描 Mac 上 EyeBreak 的二维码，或输入 6 位配对口令。</p>
      <div class="field">
        <input type="text" id="tokenInput" placeholder="例如 ABC123" style="text-transform: uppercase; text-align: center; letter-spacing: 3px; font-weight: 700;">
      </div>
      <button class="btn primary" style="width: 100%;" onclick="submitToken()">连接 Mac</button>
    </div>
  </div>

  <header class="topbar">
    <div class="brand">
      <img src="/icon.png" alt="EyeBreak">
      <div>
        <h1>EyeBreak</h1>
        <span id="macName">正在连接 Mac…</span>
      </div>
    </div>
    <div class="conn-pill">
      <span class="dot" id="connDot"></span>
      <span id="connText">连接中</span>
    </div>
  </header>

  <!-- Tab 1: Status -->
  <section class="tab-panel active" id="tab-status">
    <div class="card hero">
      <div class="phase-badge" id="phaseBadge">工作中</div>
      <div class="ring-wrap">
        <svg viewBox="0 0 220 220">
          <circle cx="110" cy="110" r="96" fill="none" stroke="var(--track)" stroke-width="14"></circle>
          <circle id="ringProgress" cx="110" cy="110" r="96" fill="none" stroke="var(--accent)" stroke-width="14"
            stroke-linecap="round" stroke-dasharray="603.19" stroke-dashoffset="603.19" style="transition: stroke-dashoffset 0.5s ease, stroke 0.3s ease;"></circle>
        </svg>
        <div class="ring-center">
          <div class="ring-time" id="ringTime">0:00</div>
          <div class="ring-sub" id="ringSub">疲劳度 0%</div>
        </div>
      </div>
      <div class="hero-msg" id="heroMsg">休息一下</div>
      <p class="hero-tip" id="heroTip">与 Mac 实时同步中</p>
    </div>

    <div class="mini-stats" style="margin-bottom: 14px;">
      <div class="kpi"><div class="val" id="kpiActive">0m</div><div class="lbl">今日用机</div></div>
      <div class="kpi"><div class="val" id="kpiRate">--</div><div class="lbl">休息完成率</div></div>
      <div class="kpi"><div class="val" id="kpiPeak">0m</div><div class="lbl">峰值疲劳</div></div>
    </div>

    <div class="card">
      <div class="section-title">快捷控制</div>
      <div class="actions-grid" id="actionsGrid">
        <button class="btn primary full" onclick="sendAction('startBreak')">立即开始休息</button>
        <button class="btn warn" onclick="sendAction('pause', {minutes: 30})">暂停 30 分钟</button>
        <button class="btn" onclick="sendAction('reset')">重置疲劳值</button>
      </div>
    </div>
  </section>

  <!-- Tab 2: Stats -->
  <section class="tab-panel" id="tab-stats">
    <div class="card">
      <div class="section-title">
        <span>今日 24 小时用机分布</span>
        <span id="statRestTotal" style="color: var(--accent);"></span>
      </div>
      <div class="chart-box" id="hourlyChart"></div>
    </div>
    <div class="card">
      <div class="section-title"><span>近 7 天趋势（分钟）</span></div>
      <div class="chart-box" id="weeklyChart"></div>
    </div>
    <div class="card">
      <div class="section-title">
        <span>今日休息记录</span>
        <a id="csvLink" href="#" style="color: var(--accent); text-decoration: none; font-size: 12px;">导出 CSV</a>
      </div>
      <div id="eventsList"><div class="empty">今天还没有休息记录</div></div>
    </div>
  </section>

  <!-- Tab 3: Settings -->
  <section class="tab-panel" id="tab-settings">
    <div class="card">
      <div class="section-title">休息规则（同步至 Mac）</div>
      <div class="field">
        <label>连续工作提醒阈值 <span id="lblThreshold">25 分钟</span></label>
        <input type="range" id="inpThreshold" min="5" max="120" step="5" oninput="syncRangeLabels()">
      </div>
      <div class="field">
        <label>每次休息时长 <span id="lblBreakDur">3 分钟</span></label>
        <input type="range" id="inpBreakDur" min="20" max="900" step="10" oninput="syncRangeLabels()">
      </div>
      <div class="field">
        <label>离开判定时长 <span id="lblIdle">30 秒</span></label>
        <input type="range" id="inpIdle" min="10" max="300" step="5" oninput="syncRangeLabels()">
      </div>
      <div class="field">
        <label>重复提醒间隔 <span id="lblRepeat">60 秒</span></label>
        <input type="range" id="inpRepeat" min="15" max="600" step="15" oninput="syncRangeLabels()">
      </div>
      <div class="field">
        <label>提醒方式</label>
        <select id="inpReminderMode">
          <option value="both">全屏遮罩 + 系统通知</option>
          <option value="fullscreen">仅全屏遮罩</option>
          <option value="notification">仅系统通知</option>
        </select>
      </div>
      <div class="switch-row">
        <span>允许跳过休息</span>
        <input type="checkbox" id="inpAllowSkip">
      </div>
      <div class="switch-row">
        <span>播放提示音</span>
        <input type="checkbox" id="inpPlaySound">
      </div>
    </div>

    <div class="card">
      <div class="section-title">自定义提示语</div>
      <div class="field">
        <label>主标题</label>
        <input type="text" id="inpMessage" maxlength="40" placeholder="休息一下">
      </div>
      <div class="field">
        <label>副标题</label>
        <input type="text" id="inpSubMessage" maxlength="80" placeholder="起身活动一下，眺望远处">
      </div>
      <button class="btn primary" style="width: 100%; margin-top: 8px;" onclick="saveSettings()">保存并同步到 Mac</button>
    </div>

    <div class="card" style="font-size: 13px; color: var(--muted); line-height: 1.6;">
      <strong style="color: var(--text);">添加到主屏幕：</strong>
      在 Safari 点击底部分享按钮 → 选择「添加到主屏幕」，即可像原生 App 一样全屏打开，永不过期。
    </div>
  </section>

  <nav class="tabbar">
    <button class="tabbtn active" onclick="switchTab('status', this)">
      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg>
      <span>状态</span>
    </button>
    <button class="tabbtn" onclick="switchTab('stats', this)">
      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M4 19h16M7 16V9M12 16V5M17 16v-4"/></svg>
      <span>统计</span>
    </button>
    <button class="tabbtn" onclick="switchTab('settings', this)">
      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.77 1.02 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/></svg>
      <span>设置</span>
    </button>
  </nav>

<script>
  const RING_LEN = 2 * Math.PI * 96;
  const params = new URLSearchParams(location.search);
  let token = params.get('token') || localStorage.getItem('eyebreak_token') || '';
  if (params.get('token')) {
    localStorage.setItem('eyebreak_token', params.get('token'));
  }

  let ws = null;
  let reconnectTimer = null;
  let latestState = null;
  let settingsDirty = false;
  let settingsInitialized = false;

  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.register('/sw.js').catch(() => {});
  }

  function showToast(msg) {
    const el = document.getElementById('toast');
    el.textContent = msg;
    el.classList.add('show');
    setTimeout(() => el.classList.remove('show'), 1800);
  }

  function fmtClock(sec) {
    sec = Math.max(0, Math.floor(sec));
    const m = Math.floor(sec / 60);
    const s = sec % 60;
    return `${m}:${String(s).padStart(2, '0')}`;
  }

  function fmtDur(sec) {
    sec = Math.max(0, Math.floor(sec));
    const h = Math.floor(sec / 3600);
    const m = Math.floor((sec % 3600) / 60);
    if (h > 0) return `${h}h${m}m`;
    if (m > 0) return `${m}m`;
    return `${sec}s`;
  }

  function setConn(state) {
    const dot = document.getElementById('connDot');
    const txt = document.getElementById('connText');
    dot.className = 'dot ' + (state === 'online' ? 'online' : state === 'offline' ? 'offline' : '');
    txt.textContent = state === 'online' ? '实时同步' : state === 'offline' ? '重连中' : '连接中';
  }

  function switchTab(name, btn) {
    document.querySelectorAll('.tab-panel').forEach(p => p.classList.remove('active'));
    document.querySelectorAll('.tabbtn').forEach(b => b.classList.remove('active'));
    document.getElementById('tab-' + name).classList.add('active');
    btn.classList.add('active');
  }

  function submitToken() {
    token = document.getElementById('tokenInput').value.trim().toUpperCase();
    localStorage.setItem('eyebreak_token', token);
    document.getElementById('authOverlay').classList.remove('show');
    fetchState();
    connectWS();
  }

  async function fetchState() {
    try {
      const q = token ? `?token=${encodeURIComponent(token)}` : '';
      const res = await fetch('/api/state' + q, { headers: token ? { 'X-EyeBreak-Token': token } : {} });
      if (res.status === 401) {
        document.getElementById('authOverlay').classList.add('show');
        setConn('offline');
        return;
      }
      if (res.ok) {
        const data = await res.json();
        render(data);
        document.getElementById('csvLink').href = '/api/export.csv' + q;
      }
    } catch (e) {
      setConn('offline');
    }
  }

  function connectWS() {
    if (ws && (ws.readyState === 0 || ws.readyState === 1)) return;
    const proto = location.protocol === 'https:' ? 'wss' : 'ws';
    const q = token ? `?token=${encodeURIComponent(token)}` : '';
    try {
      ws = new WebSocket(`${proto}://${location.host}/ws${q}`);
    } catch (e) {
      setConn('offline');
      scheduleReconnect();
      return;
    }

    ws.onopen = () => setConn('online');
    ws.onmessage = (evt) => {
      try {
        const data = JSON.parse(evt.data);
        render(data);
      } catch (_) {}
    };
    ws.onclose = () => {
      setConn('offline');
      scheduleReconnect();
    };
    ws.onerror = () => {
      ws.close();
    };
  }

  function scheduleReconnect() {
    clearTimeout(reconnectTimer);
    reconnectTimer = setTimeout(() => {
      fetchState();
      connectWS();
    }, 2000);
  }

  async function sendAction(action, extra = {}) {
    const payload = Object.assign({ action }, extra);
    if (ws && ws.readyState === 1) {
      ws.send(JSON.stringify(payload));
      showToast('已发送至 Mac');
      return;
    }
    try {
      const q = token ? `?token=${encodeURIComponent(token)}` : '';
      const res = await fetch('/api/action' + q, {
        method: 'POST',
        headers: Object.assign({ 'Content-Type': 'application/json' }, token ? { 'X-EyeBreak-Token': token } : {}),
        body: JSON.stringify(payload)
      });
      if (res.status === 401) {
        document.getElementById('authOverlay').classList.add('show');
        return;
      }
      if (res.ok) {
        showToast('已发送至 Mac');
        setTimeout(fetchState, 200);
      }
    } catch (_) {
      showToast('发送失败，请检查 Wi-Fi');
    }
  }

  function render(s) {
    latestState = s;
    document.getElementById('macName').textContent = s.macName || 'Mac';
    document.getElementById('csvLink').href = '/api/export.csv' + (token ? `?token=${encodeURIComponent(token)}` : '');

    const badge = document.getElementById('phaseBadge');
    badge.textContent = s.phaseLabel || s.phase;
    badge.className = 'phase-badge ' + s.phase;

    const ring = document.getElementById('ringProgress');
    const timeEl = document.getElementById('ringTime');
    const subEl = document.getElementById('ringSub');
    const msgEl = document.getElementById('heroMsg');
    const tipEl = document.getElementById('heroTip');

    let ratio = s.fatigueRatio || 0;
    let color = 'var(--accent)';

    if (s.phase === 'breaking') {
      ratio = s.breakTotalSeconds > 0 ? s.breakRemainingSeconds / s.breakTotalSeconds : 0;
      color = 'var(--danger)';
      timeEl.textContent = fmtClock(s.breakRemainingSeconds);
      subEl.textContent = '休息倒计时';
      msgEl.textContent = s.customMessage || '休息一下';
      tipEl.textContent = s.customSubMessage || '';
    } else if (s.phase === 'paused') {
      color = 'var(--warn)';
      timeEl.textContent = s.pauseRemainingSeconds != null ? fmtClock(s.pauseRemainingSeconds) : '已暂停';
      subEl.textContent = `当前疲劳 ${Math.round(ratio * 100)}%`;
      msgEl.textContent = '监测已暂停';
      tipEl.textContent = '点击下方按钮随时恢复';
    } else if (s.phase === 'snoozed') {
      color = 'var(--warn)';
      ratio = 1;
      timeEl.textContent = fmtClock(s.snoozeRemainingSeconds);
      subEl.textContent = '稍后再次提醒';
      msgEl.textContent = '已延后休息';
      tipEl.textContent = '记得适时活动一下哦';
    } else {
      if (ratio >= 0.85) color = 'var(--danger)';
      else if (ratio >= 0.6) color = 'var(--warn)';
      timeEl.textContent = fmtClock(Math.max(0, s.thresholdSeconds - s.fatigueSeconds));
      subEl.textContent = `疲劳度 ${Math.round(ratio * 100)}%`;
      msgEl.textContent = s.phase === 'idleRecovering' ? '检测到离开，疲劳自动恢复中' : '距离下次休息';
      tipEl.textContent = s.isScreenLocked ? 'Mac 屏幕已锁定' : (s.idleSeconds >= 5 ? `Mac 已空闲 ${s.idleSeconds} 秒` : `累计疲劳 ${fmtClock(s.fatigueSeconds)} / ${fmtClock(s.thresholdSeconds)}`);
    }

    ring.style.stroke = color;
    ring.style.strokeDashoffset = String(RING_LEN * (1 - Math.max(0, Math.min(1, ratio))));

    // Actions
    const actions = document.getElementById('actionsGrid');
    if (s.phase === 'breaking') {
      actions.innerHTML = `
        ${s.allowSkip ? `<button class="btn danger" onclick="sendAction('skipBreak')">跳过休息</button>` : `<button class="btn" disabled>已禁止跳过</button>`}
        <button class="btn warn" onclick="sendAction('snoozeBreak')">延后 ${Math.round((s.snoozeSeconds || 120) / 60)} 分钟</button>
      `;
    } else if (s.phase === 'paused' || s.phase === 'snoozed') {
      actions.innerHTML = `
        <button class="btn primary full" onclick="sendAction('resume')">继续监测</button>
        <button class="btn" onclick="sendAction('startBreak')">立即休息</button>
        <button class="btn" onclick="sendAction('reset')">重置疲劳</button>
      `;
    } else {
      actions.innerHTML = `
        <button class="btn primary full" onclick="sendAction('startBreak')">立即开始休息</button>
        <button class="btn warn" onclick="sendAction('pause', {minutes: 30})">暂停 30 分钟</button>
        <button class="btn" onclick="sendAction('reset')">重置疲劳值</button>
      `;
    }

    // Today KPIs
    const t = s.today || {};
    document.getElementById('kpiActive').textContent = fmtDur(t.activeSeconds || 0);
    const totalDone = (t.breaksCompleted || 0) + (t.breaksSkipped || 0);
    document.getElementById('kpiRate').textContent = totalDone > 0 ? Math.round(((t.breaksCompleted || 0) / totalDone) * 100) + '%' : '--';
    document.getElementById('kpiPeak').textContent = fmtDur(t.peakFatigueSeconds || 0);
    document.getElementById('statRestTotal').textContent = `累计休息 ${fmtDur(t.restSeconds || 0)}`;

    renderBarChart('hourlyChart', (t.hourlyActiveSeconds || Array(24).fill(0)).map((v, i) => ({
      label: i % 4 === 0 ? `${i}h` : '',
      val: Math.round(v / 60)
    })));

    const days = s.recentDays || [];
    renderBarChart('weeklyChart', days.map(d => ({
      label: (d.dateKey || '').slice(5).replace('-', '/'),
      val: Math.round((d.activeSeconds || 0) / 60)
    })));

    const evList = document.getElementById('eventsList');
    const events = (t.events || []).slice().reverse().slice(0, 15);
    if (!events.length) {
      evList.innerHTML = '<div class="empty">今天还没有休息记录</div>';
    } else {
      evList.innerHTML = events.map(ev => {
        const dt = new Date(ev.timestamp);
        const hm = `${String(dt.getHours()).padStart(2, '0')}:${String(dt.getMinutes()).padStart(2, '0')}`;
        const label = ev.outcome === 'completed' ? '已完成' : ev.outcome === 'skipped' ? '已跳过' : '自然恢复';
        return `<div class="event-row">
          <div><strong>${hm}</strong> <span style="color: var(--muted); font-size: 12px; margin-left: 6px;">休息 ${fmtDur(ev.actualSeconds || 0)}</span></div>
          <span class="tag ${ev.outcome}">${label}</span>
        </div>`;
      }).join('');
    }

    if (!settingsInitialized && !settingsDirty && s.settings) {
      populateSettings(s.settings);
      settingsInitialized = true;
    }
  }

  function renderBarChart(containerId, items) {
    const el = document.getElementById(containerId);
    if (!items.length) { el.innerHTML = '<div class="empty">暂无数据</div>'; return; }
    const maxVal = Math.max(10, ...items.map(i => i.val));
    const w = 320, h = 138, padB = 22, padT = 8;
    const barGap = 4;
    const barW = Math.max(4, (w - barGap * (items.length - 1)) / items.length);
    const bars = items.map((item, idx) => {
      const x = idx * (barW + barGap);
      const bh = Math.max(item.val > 0 ? 4 : 1, ((h - padB - padT) * item.val) / maxVal);
      const y = h - padB - bh;
      const fill = item.val > 0 ? 'var(--accent)' : 'var(--track)';
      return `<rect x="${x.toFixed(1)}" y="${y.toFixed(1)}" width="${barW.toFixed(1)}" height="${bh.toFixed(1)}" rx="3" fill="${fill}"></rect>`
        + (item.label ? `<text x="${(x + barW / 2).toFixed(1)}" y="${h - 4}" text-anchor="middle" font-size="10" fill="var(--muted)">${item.label}</text>` : '');
    }).join('');
    el.innerHTML = `<svg viewBox="0 0 ${w} ${h}" width="100%" height="100%" preserveAspectRatio="none">${bars}</svg>`;
  }

  function populateSettings(cfg) {
    document.getElementById('inpThreshold').value = cfg.fatigueThresholdMinutes;
    document.getElementById('inpBreakDur').value = cfg.breakDurationSeconds;
    document.getElementById('inpIdle').value = cfg.idleThresholdSeconds;
    document.getElementById('inpRepeat').value = cfg.repeatRemindSeconds;
    document.getElementById('inpReminderMode').value = cfg.reminderMode;
    document.getElementById('inpAllowSkip').checked = !!cfg.allowSkip;
    document.getElementById('inpPlaySound').checked = !!cfg.playSound;
    document.getElementById('inpMessage').value = cfg.customMessage || '';
    document.getElementById('inpSubMessage').value = cfg.customSubMessage || '';
    syncRangeLabels();
  }

  function syncRangeLabels() {
    settingsDirty = true;
    document.getElementById('lblThreshold').textContent = document.getElementById('inpThreshold').value + ' 分钟';
    const bd = Number(document.getElementById('inpBreakDur').value);
    document.getElementById('lblBreakDur').textContent = bd >= 60 ? `${Math.floor(bd / 60)}分${bd % 60 ? (bd % 60) + '秒' : ''}` : `${bd} 秒`;
    document.getElementById('lblIdle').textContent = document.getElementById('inpIdle').value + ' 秒';
    document.getElementById('lblRepeat').textContent = document.getElementById('inpRepeat').value + ' 秒';
  }

  function saveSettings() {
    const patch = {
      fatigueThresholdMinutes: Number(document.getElementById('inpThreshold').value),
      breakDurationSeconds: Number(document.getElementById('inpBreakDur').value),
      idleThresholdSeconds: Number(document.getElementById('inpIdle').value),
      repeatRemindSeconds: Number(document.getElementById('inpRepeat').value),
      reminderMode: document.getElementById('inpReminderMode').value,
      allowSkip: document.getElementById('inpAllowSkip').checked,
      playSound: document.getElementById('inpPlaySound').checked,
      customMessage: document.getElementById('inpMessage').value.trim(),
      customSubMessage: document.getElementById('inpSubMessage').value.trim()
    };
    sendAction('updateSettings', { settings: patch });
    settingsDirty = false;
  }

  fetchState();
  connectWS();
  setInterval(() => {
    if (!ws || ws.readyState !== 1) fetchState();
  }, 4000);
</script>
</body>
</html>
"""#
}
