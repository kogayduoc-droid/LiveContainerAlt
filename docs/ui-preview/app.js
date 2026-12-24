/* LiveContainerAlt — UI preview mockup
   Reimplementation of the SwiftUI screens in the rework branch:
   LCSpringBoardView / LCAppListView(list+grid) / LCDashboardView / LCProView
   + Settings → Interface (LCUIMode picker).
   Colours, sizes and radii are taken from the Swift sources. */

const APPS = [
  ['pojav', 'PojavLauncher', 'com.mojang.pojavlauncher', '🔥', '#ff8a3d', '#d63b1f', 'ready', 'private', false],
  ['mc', 'Minecraft', 'com.mojang.minecraftpe', '🟩', '#6fd06f', '#2e8b57', 'jit', 'private', false],
  ['stardew', 'Stardew Valley', 'com.chucklefish.stardewvalley', '🌾', '#f6c86a', '#c8871b', 'ready', 'private', false],
  ['terraria', 'Terraria', 'com.505games.terraria', '🌳', '#4fbf8b', '#1c6b52', 'ready', 'shared', false],
  ['deadcells', 'Dead Cells', 'com.playdigious.deadcells', '⚔️', '#5b7cfa', '#26308c', 'ready', 'private', false],
  ['sts', 'Slay the Spire', 'com.humble.SlayTheSpire', '🃏', '#b98af5', '#5b2fa8', 'ready', 'private', false],
  ['btd6', 'Bloons TD 6', 'com.ninjakiwi.bloonstd6', '🐒', '#ffd166', '#e08b00', 'jit', 'shared', false],
  ['gd', 'Geometry Dash', 'com.robtop.geometrydash', '🔺', '#4dd2ff', '#0a6ea8', 'ready', 'private', false],
  ['cytus', 'Cytus II', 'com.rayark.cytus2', '🎵', '#ff6fa5', '#7b1e5a', 'ready', 'private', false],
  ['dt2', 'Dead Trigger 2', 'com.madfingergames.deadtrigger2', '🔫', '#8d99ae', '#2b2f3a', 'b32', 'private', false],
  ['mv', 'Monument Valley', 'com.ustwo.monumentvalley', '🏛', '#f0a6ca', '#a4508b', 'ready', 'private', false],
  ['alto', 'Alto’s Odyssey', 'com.snowman.alto', '🏂', '#7fd1e8', '#2a5f8f', 'ready', 'private', false],
  ['bastion', 'Bastion', 'com.supergiant.bastion', '🛡', '#f2b880', '#a55b2a', 'ready', 'private', false],
  ['kotor', 'KOTOR', 'com.aspyr.kotor', '⭐', '#ffd75e', '#b07d00', 'ready', 'shared', false],
  ['papers', 'Papers, Please', 'com.dukope.papersplease', '📄', '#cfd6df', '#6b7480', 'ready', 'private', false],
  ['metro', 'Mini Metro', 'com.dinopoloclub.minimetro', '🚇', '#ff8f6b', '#b5331f', 'ready', 'private', false],
  ['device6', 'DEVICE 6', 'com.simogo.device6', '🔢', '#9aa7b8', '#3a4250', 'b32', 'private', false],
  ['limbo', 'LIMBO', 'com.playdead.limbo', '🌑', '#5c6470', '#12151a', 'ready', 'private', false],
  ['room', 'The Room', 'com.fireproof.theroom', '🔐', '#c9a227', '#4d3a06', 'ready', 'private', true],
  ['florence', 'Florence', 'com.annapurna.florence', '💌', '#ffb3ba', '#c04e63', 'ready', 'private', false]
].map(([id, name, bundle, emoji, c1, c2, state, container, locked]) => ({ id, name, bundle, emoji, c1, c2, state, container, locked }));

const HIDDEN = [
  { id: 'vault', name: 'Hidden Vault', bundle: 'com.example.vault', emoji: '🗝', c1: '#8e9bb3', c2: '#2c3444', state: 'ready', container: 'private', locked: true },
  { id: 'testipa', name: 'Test IPA', bundle: 'com.test.ipa', emoji: '🧪', c1: '#a1f0c8', c2: '#1c6b52', state: 'jit', container: 'private', locked: true }
];

const STATE_LABEL = { ready: 'Ready', jit: 'JIT', b32: '32-bit' };
const STATE_COLOR = { ready: '#5ee0a0', jit: '#c9a6ff', b32: '#ff9f66' };

const S = {
  mode: 'springboard',   // springboard | classic | dashboard | pro | settings
  layout: 'list',        // classic: list | grid
  page: 0,
  spot: false,
  query: '',
  unlocked: false,
  ctx: null,             // { id, x, y }
  sheet: null,           // app id for modal sheet
  section: 'home',       // dashboard section
  proSection: 'apps',
  stSection: 'interface', // settings scroll anchor (unused visual)
  detail: null,          // pro detail app id
  filter: '',
  toast: null
};

const $ = (sel, root = document) => root.querySelector(sel);
const screen = () => $('#screen');

/* ---------- helpers ---------- */

function art(a, extra = '') {
  return `<div class="art ${extra}" style="background:linear-gradient(140deg,${a.c1},${a.c2})">${a.emoji}</div>`;
}

function badges(a) {
  if (a.locked) return `<div class="badge lock">🔒</div>`;
  if (a.state === 'jit') return `<div class="badge jit">JIT</div>`;
  if (a.state === 'b32') return `<div class="badge b32">32</div>`;
  return '';
}

function tagFor(a) {
  return a.container === 'shared'
    ? '<span class="tag shared">Shared</span>'
    : '<span class="tag private">Private</span>';
}

function statusTag(a) {
  return `<span class="tag ${a.state}">${STATE_LABEL[a.state]}</span>`;
}

function statusbar(dark) {
  return `<div class="statusbar ${dark ? 'dark-ink' : ''}">
      <div>9:41</div>
      <div class="sb-right">
        <span class="bars"><i style="height:4px"></i><i style="height:6px"></i><i style="height:8px"></i><i style="height:10px"></i></span>
        <span style="font-size:11px;font-weight:700">5G</span>
        <span class="battery"></span>
      </div>
    </div>`;
}

function toast(msg) {
  S.toast = msg;
  render();
  clearTimeout(toast._t);
  toast._t = setTimeout(() => { S.toast = null; render(); }, 1500);
}

/* ---------- SpringBoard ---------- */

const CHUNK = 20;

function springboard() {
  const pages = [];
  for (let i = 0; i < APPS.length; i += CHUNK) pages.push(APPS.slice(i, i + CHUNK));
  if (!pages.length) pages.push([]);
  const pageCount = pages.length + 1;
  if (S.page > pageCount - 1) S.page = pageCount - 1;

  const dots = Array.from({ length: pageCount }, (_, i) =>
    `<i class="${i === S.page ? 'on' : ''}" data-act="page:${i}"></i>`).join('');

  const dockApps = APPS.slice(0, 4);
  const dock = `<div class="sb-dock">${dockApps.map(a =>
    `<div data-act="run:${a.id}" data-ctx="${a.id}" style="position:relative">${art(a)}${badges(a)}</div>`).join('')}</div>`;

  let pageHTML;
  if (S.page < pages.length) {
    const chunk = pages[S.page];
    pageHTML = chunk.length
      ? `<div class="sb-grid">${chunk.map(a => `
          <div class="sb-icon" data-act="run:${a.id}" data-ctx="${a.id}">
            <div style="position:relative">${art(a)}${badges(a)}</div>
            <div class="name">${a.name}</div>
          </div>`).join('')}</div>`
      : `<div class="sb-hidden" style="padding-top:120px">
           <div class="big">➕</div>
           <h3 style="font-size:15px">No apps yet</h3>
           <p style="font-size:12px;padding:0 40px">Install IPAs from Sources or the ↗ button</p>
         </div>`;
  } else {
    pageHTML = S.unlocked
      ? (HIDDEN.length
        ? `<div class="sb-grid">${HIDDEN.map(a => `
            <div class="sb-icon" data-act="run:${a.id}" data-ctx="${a.id}">
              <div style="position:relative">${art(a)}${badges(a)}</div>
              <div class="name">${a.name}</div>
            </div>`).join('')}</div>`
        : `<div class="sb-hidden"><div class="big">🙈</div><h3 style="font-size:15px">No hidden apps</h3></div>`)
      : `<div class="sb-hidden">
           <div class="big">🔒</div>
           <h3>Hidden Apps</h3>
           <p>Authenticate to show hidden apps</p>
           <button data-act="unlock">Unlock</button>
         </div>`;
  }

  const tabbar = `<div class="tabbar">
      <div class="on"><span>▣</span>Apps</div>
      <div data-act="toast:Sources"><span>📚</span>Sources</div>
      <div data-act="toast:Tweaks"><span>🔧</span>Tweaks</div>
      <div data-act="mode:settings"><span>⚙️</span>Settings</div>
    </div>`;

  const spotlight = S.spot ? spotlightHTML() : '';

  return `<div class="sb">
      <div class="sb-wall"></div>
      ${statusbar(false)}
      <div class="sb-search" data-act="spot"><span>🔍</span><span>Spotlight</span></div>
      <div class="sb-pages"><div class="sb-page">${pageHTML}</div></div>
      <div class="sb-dots">${dots}</div>
      ${dock}
      ${tabbar}
      ${spotlight}
      ${S.ctx ? ctxHTML() : ''}
      ${S.sheet ? sheetHTML() : ''}
    </div>`;
}

function spotlightHTML() {
  const q = S.query.trim().toLowerCase();
  const results = q
    ? APPS.filter(a => a.name.toLowerCase().includes(q) || a.bundle.toLowerCase().includes(q))
    : APPS.slice(0, 5);
  return `<div class="spot">
      <div class="spot-field">
        <span>🔍</span>
        <input id="spot-input" placeholder="Search apps" value="${S.query}" autocomplete="off">
      </div>
      <div class="spot-list">
        ${results.length ? results.map(a => `
          <div class="spot-row" data-act="settings:${a.id}">
            ${art(a)}
            <div><div class="t">${a.name}</div><div class="s">${a.bundle}</div></div>
          </div>`).join('') : `<div style="text-align:center;opacity:.5;font-size:13px;padding-top:20px">No results</div>`}
      </div>
      <div class="spot-close" data-act="spot-close">Cancel</div>
    </div>`;
}

function ctxHTML() {
  const a = [...APPS, ...HIDDEN].find(x => x.id === S.ctx.id);
  if (!a) return '';
  return `<div class="ctx" style="left:${S.ctx.x}px;top:${S.ctx.y}px">
      <div class="ctx-head">${art(a)}<b>${a.name}</b></div>
      <button data-act="run:${a.id}">▶︎ &nbsp;Run</button>
      <button data-act="toast:Run in multitask">▭ &nbsp;Multitask</button>
      <button data-act="settings:${a.id}">⚙︎ &nbsp;Settings</button>
      <button data-act="toast:Opening data folder…">🗀 &nbsp;Open data folder</button>
      <button class="danger" data-act="uninstall:${a.id}">🗑 &nbsp;Uninstall</button>
    </div>`;
}

/* ---------- classic Apps (list / grid) ---------- */

function classic() {
  const rows = S.filter
    ? APPS.filter(a => a.name.toLowerCase().includes(S.filter.toLowerCase()) || a.bundle.includes(S.filter))
    : APPS;

  const body = S.layout === 'grid'
    ? `<div class="cl-grid">${rows.map(a => `
        <div class="cl-cell" data-act="settings:${a.id}" data-ctx="${a.id}">
          <div style="position:relative">${art(a)}${badges(a)}</div>
          <div class="n">${a.name}</div>
          <div class="st" style="color:${STATE_COLOR[a.state]}">${STATE_LABEL[a.state]}</div>
        </div>`).join('')}</div>`
    : `<div class="cl-list">${rows.map(a => `
        <div class="cl-card" data-act="settings:${a.id}" data-ctx="${a.id}">
          ${art(a)}
          <div class="meta">
            <div class="n">${a.name}${a.locked ? ' 🔒' : ''} ${tagFor(a)}${a.state !== 'ready' ? statusTag(a) : ''}</div>
            <div class="b">${a.bundle}</div>
          </div>
          <button class="run-btn" data-act="run:${a.id}">Run</button>
        </div>`).join('')}</div>`;

  return `<div class="classic">
      <div class="cl-nav">
        <div class="cl-navrow">
          <div class="cl-title">Apps</div>
          <div class="cl-tools">
            <button class="chip-btn" data-act="toast:Search">🔍</button>
            <button class="chip-btn" data-act="toast:Add IPA">＋</button>
          </div>
        </div>
        <div style="display:flex;justify-content:flex-end">
          <div class="cl-seg">
            <button class="${S.layout === 'list' ? 'on' : ''}" data-act="layout:list">List</button>
            <button class="${S.layout === 'grid' ? 'on' : ''}" data-act="layout:grid">Grid</button>
          </div>
        </div>
      </div>
      <div class="cl-body">${body}
        <div style="text-align:center;font-size:11.5px;opacity:.45;margin-top:16px">${rows.length} apps</div>
      </div>
      ${S.sheet ? sheetHTML() : ''}
      <div class="tabbar" style="background:rgba(246,246,250,.85);border-top-color:rgba(0,0,0,.1)">
        <div class="on" style="color:#0a7cff"><span>▣</span>Apps</div>
        <div style="color:#7b8291" data-act="toast:Sources"><span>📚</span>Sources</div>
        <div style="color:#7b8291" data-act="toast:Tweaks"><span>🔧</span>Tweaks</div>
        <div style="color:#7b8291" data-act="mode:settings"><span>⚙️</span>Settings</div>
      </div>
    </div>`;
}

/* ---------- Dashboard ---------- */

function dashboard() {
  const rail = `<div class="railnav">
      <div class="logo">📦</div>
      <button class="${S.section === 'home' ? 'on' : ''}" data-act="dash:home"><span>🏠</span><em>Home</em></button>
      <button class="${S.section === 'apps' ? 'on' : ''}" data-act="dash:apps"><span>▦</span><em>Apps</em></button>
      <button class="${S.section === 'sources' ? 'on' : ''}" data-act="dash:sources"><span>📚</span><em>Srce</em></button>
      <button class="${S.section === 'tweaks' ? 'on' : ''}" data-act="dash:tweaks"><span>🔧</span><em>Tweak</em></button>
      <button class="${S.section === 'settings' ? 'on' : ''}" data-act="dash:settings"><span>⚙️</span><em>Set</em></button>
    </div>`;

  let body = '';
  if (S.section === 'home') {
    const hero = APPS[0];
    body = `<div class="dash-body">
        <div class="dx-kicker">Welcome back 👋</div>
        <h2 class="dx-title">Dashboard</h2>

        <div class="hero">
          ${art(hero)}
          <div style="flex:1">
            <div class="k">CONTINUE</div>
            <div class="n">${hero.name}</div>
            <div class="s">Private container</div>
          </div>
          <button class="run-btn" data-act="run:${hero.id}">▶︎</button>
        </div>

        <div class="stat-grid">
          <div class="stat"><b style="color:#66b5ff">${APPS.length}</b><span>Apps</span></div>
          <div class="stat"><b style="color:#ff9e66">${HIDDEN.length}</b><span>Hidden</span></div>
          <div class="stat"><b style="color:#5ee0a0">14</b><span>Containers</span></div>
          <div class="stat"><b style="color:#c7a0ff">6</b><span>Tweak folders</span></div>
        </div>

        <div class="dx-h">Your apps</div>
        <div class="apps-strip">
          ${APPS.slice(0, 10).map(a => `
            <div class="mini" data-act="dash:apps">
              ${art(a)}
              <div class="n">${a.name}</div>
              <div class="st" style="color:${STATE_COLOR[a.state]}">${STATE_LABEL[a.state]}</div>
            </div>`).join('')}
        </div>

        <div class="dx-h">Quick actions</div>
        <div class="quick">
          <button data-act="dash:settings"><span class="e">🔑</span><span class="l">Import cert</span></button>
          <button data-act="dash:settings"><span class="e">⚡</span><span class="l">Diagnose</span></button>
          <button data-act="dash:tweaks"><span class="e">✍️</span><span class="l">Sign all</span></button>
          <button data-act="dash:sources"><span class="e">➕</span><span class="l">Source</span></button>
        </div>

        <div class="dx-h">Status</div>
        <div class="status-box">
          <div class="status-row"><span>Apps installed</span><span>${APPS.length}</span></div>
          <div class="status-row"><span>Hidden apps</span><span>${HIDDEN.length}</span></div>
          <div class="status-row"><span>Sources</span><span>Enabled</span></div>
          <div class="status-row"><span>Interface</span><span>Dashboard</span></div>
        </div>

        <div class="foot">LiveContainer 3.1.5 (27.2) · AGPL-3.0</div>
      </div>`;
  } else if (S.section === 'apps') {
    body = `<div class="dash-body">
        <h2 class="dx-title" style="padding-top:4px">Apps</h2>
        ${APPS.map(a => `
          <div class="dash-row" data-act="settings:${a.id}" data-ctx="${a.id}">
            ${art(a)}
            <div style="flex:1;min-width:0">
              <div class="n">${a.name} ${tagFor(a)}${a.locked ? ' 🔒' : ''}</div>
              <div class="b">${a.bundle}</div>
            </div>
            <button class="run-btn" data-act="run:${a.id}">Run</button>
          </div>`).join('')}
        <div style="text-align:center;font-size:12px;opacity:.4;margin-top:8px">${APPS.length} apps</div>
      </div>`;
  } else if (S.section === 'settings') {
    body = settingsBody('dashboard');
  } else {
    body = `<div class="dash-body">
        <h2 class="dx-title">${S.section === 'sources' ? 'Sources' : 'Tweaks'}</h2>
        <div class="form-box">
          ${(S.section === 'sources'
            ? [['AltStore (sideverse)', 'v2 · 12 apps'], ['SideStore OSS', 'nightly'], ['Community repo', 'last checked 2h ago']]
            : [['Frida', 'Injected'], ['Choicy', 'Injected'], ['Cephei', 'Injected'], ['Satella', 'Disabled']]
          ).map(([n, s]) => `<div class="form-row"><span>${n}</span><span class="v">${s}</span></div>`).join('')}
        </div>
      </div>`;
  }

  return `<div class="dash">
      <div class="dash-bg"></div>
      ${statusbar(false)}
      ${rail}
      <div class="dash-split"></div>
      ${body}
      ${S.sheet ? sheetHTML() : ''}
    </div>`;
}

/* ---------- Pro ---------- */

function pro() {
  const rail = `<div class="railnav pro-rail">
      <div class="logo">📦</div>
      <button class="${S.proSection === 'apps' ? 'on' : ''}" data-act="pro:apps"><span>▦</span><em>Apps</em></button>
      <button class="${S.proSection === 'sources' ? 'on' : ''}" data-act="pro:sources"><span>📚</span><em>Srce</em></button>
      <button class="${S.proSection === 'tweaks' ? 'on' : ''}" data-act="pro:tweaks"><span>🔧</span><em>Tweak</em></button>
      <button class="${S.proSection === 'settings' ? 'on' : ''}" data-act="pro:settings"><span>⚙️</span><em>Set</em></button>
    </div>`;

  let main;
  if (S.proSection === 'apps') {
    const rows = S.filter
      ? APPS.filter(a => a.name.toLowerCase().includes(S.filter.toLowerCase()) || a.bundle.includes(S.filter))
      : APPS;
    main = `<div class="pro-toolbar">
        <div class="pro-filter">
          <span style="font-size:12.5px;color:rgba(255,255,255,.5)">🔍</span>
          <input id="pro-input" placeholder="Filter by name or bundle id…" value="${S.filter}" autocomplete="off">
        </div>
      </div>
      <div class="pro-table">
        <div class="pro-thead"><div class="c1">NAME</div><div class="c2">CONTAINER</div><div class="c3">RUN</div></div>
        ${rows.map(a => `
          <div class="pro-row ${S.detail === a.id ? 'sel' : ''}" data-act="pro-select:${a.id}" data-ctx="${a.id}">
            ${art(a)}
            <div class="main">
              <div class="n">${a.name}${a.locked ? ' 🔒' : ''}${a.state === 'b32' ? ' <span class="tag b32">32</span>' : ''}</div>
              <div class="b">${a.bundle}</div>
            </div>
            <div class="cont" style="color:${a.container === 'shared' ? '#c0a3ff' : '#8fc4ff'}">${a.container === 'shared' ? 'Shared' : 'Private'}</div>
            <div class="go" data-act="run:${a.id}">▶︎</div>
          </div>`).join('')}
        ${rows.length ? `<div class="pro-count">${rows.length} apps · tap a row to open its settings</div>`
          : `<div style="text-align:center;padding-top:60px;opacity:.45;font-size:13px">No matches</div>`}
      </div>`;
  } else if (S.proSection === 'settings') {
    main = settingsBody('pro', true);
  } else {
    main = `<div class="dash-body nopad" style="padding:62px 14px 20px">
        <h2 class="dx-title">${S.proSection === 'sources' ? 'Sources' : 'Tweaks'}</h2>
        <div class="form-box">
          ${(S.proSection === 'sources'
            ? [['AltStore (sideverse)', 'v2 · 12 apps'], ['SideStore OSS', 'nightly'], ['Community repo', 'last checked 2h ago']]
            : [['Frida', 'Injected'], ['Choicy', 'Injected'], ['Cephei', 'Injected'], ['Satella', 'Disabled']]
          ).map(([n, s]) => `<div class="form-row"><span>${n}</span><span class="v">${s}</span></div>`).join('')}
        </div>
      </div>`;
  }

  const detailApp = APPS.find(a => a.id === S.detail);
  const detail = detailApp ? `<div class="detail">
      <div class="detail-head">
        ${art(detailApp)}
        <b>${detailApp.name}</b>
        <button data-act="detail-close">✕</button>
      </div>
      <div class="detail-body">${appSettingsBody(detailApp, 'pro')}</div>
    </div>` : '';

  return `<div class="pro">
      <div class="pro-bg"></div>
      ${statusbar(false)}
      ${rail}
      <div class="dash-split"></div>
      <div class="pro-main">${main}</div>
      ${detail}
    </div>`;
}

/* ---------- Settings (Interface) ---------- */

function settingsBody(host) {
  const pick = (m, label) => `<button class="${S.mode === m ? 'on' : ''}" data-act="mode:${m}">${label}</button>`;
  return `<div class="settings" style="${host === 'pro' ? 'position:absolute;inset:0' : 'position:static;background:transparent;padding:0'}">
      <div class="grp">
        <h4>Interface</h4>
        <div class="set-box">
          <div class="set-row" style="display:block">
            <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;margin-bottom:9px">
              <span>UI style</span>
            </div>
            <div class="seg-ios" style="width:100%">
              ${pick('springboard', 'SpringBoard')}
              ${pick('dashboard', 'Dashboard')}
              ${pick('pro', 'Pro')}
            </div>
            <small style="display:block;margin-top:9px;font-size:10.5px;color:rgba(255,255,255,.45);line-height:1.5">
              SpringBoard: home screen + dock. Dashboard: sidebar + overview. Pro: sidebar + table + detail panel.
            </small>
          </div>
          <div class="set-row"><span>Dynamic colors</span><span class="switch on"></span></div>
          <div class="set-row"><span>Dark mode icon<small>iOS 18+</small></span><span class="switch"></span></div>
          <div class="set-row"><span>App list layout<small>List / Grid in the Apps tab</small></span>
            <div class="cl-seg" style="background:rgba(120,120,128,.22)">
              <button class="${S.layout === 'list' ? 'on' : ''}" data-act="layout:list">List</button>
              <button class="${S.layout === 'grid' ? 'on' : ''}" data-act="layout:grid">Grid</button>
            </div>
          </div>
        </div>
      </div>
      <div class="grp">
        <h4>General</h4>
        <div class="set-box">
          <div class="form-row"><span>Version</span><span class="v">3.1.5 (27.2)</span></div>
          <div class="form-row"><span>Certificate</span><span class="v">Imported</span></div>
          <div class="form-row"><span>Multiple LiveContainer</span><span class="v">Off</span></div>
        </div>
      </div>
    </div>`;
}

function appSettingsBody(a, host) {
  return `
    <div class="form-h">App</div>
    <div class="form-box">
      <div class="form-row"><span>${a.name}</span><span class="v">${a.bundle}</span></div>
      <div class="form-row"><span>Container</span><span class="v">${a.container === 'shared' ? 'Shared' : 'Private'}</span></div>
      <div class="form-row"><span>Container folder</span><span class="v">${a.id}-data</span></div>
    </div>
    <div class="form-h">Runtime</div>
    <div class="form-box">
      <div class="form-row"><span>Enable JIT</span><span class="switch ${a.state === 'jit' ? 'on' : ''}"></span></div>
      <div class="form-row"><span>Launch in multitask</span><span class="switch"></span></div>
      <div class="form-row"><span>32-bit app</span><span class="switch ${a.state === 'b32' ? 'on' : ''}"></span></div>
      <div class="form-row"><span>Tweak injection</span><span class="switch on"></span></div>
    </div>
    <div class="form-h">Privacy</div>
    <div class="form-box">
      <div class="form-row"><span>Hide this app</span><span class="switch ${a.locked ? 'on' : ''}"></span></div>
      <div class="form-row"><span>Lock with Face ID</span><span class="switch ${a.locked ? 'on' : ''}"></span></div>
    </div>
    <div class="form-h">Actions</div>
    <div class="form-box">
      <div class="form-row" data-act="run:${a.id}" style="cursor:pointer"><span>▶︎ Run</span></div>
      <div class="form-row" data-act="toast:Opening data folder…" style="cursor:pointer"><span>🗀 Open data folder</span></div>
      <div class="form-row" data-act="uninstall:${a.id}" style="cursor:pointer;color:#ff7a7a"><span>🗑 Uninstall</span></div>
    </div>
    ${host === 'pro' ? '' : `<div style="height:20px"></div>`}`;
}

function sheetHTML() {
  const a = APPS.find(x => x.id === S.sheet) || HIDDEN.find(x => x.id === S.sheet);
  if (!a) return '';
  return `<div class="spot" style="background:rgba(8,9,14,.5);padding:52px 12px 24px;justify-content:flex-end">
      <div style="background:#15171d;border:0.5px solid rgba(255,255,255,.14);border-radius:22px;max-height:78%;overflow-y:auto;padding:14px">
        <div style="display:flex;align-items:center;gap:10px;margin-bottom:6px">
          ${art(a)}
          <b style="font-size:15px;flex:1">${a.name}</b>
          <button data-act="sheet-close" style="border:0;width:26px;height:26px;border-radius:8px;background:rgba(255,255,255,.1);color:#fff;cursor:pointer">✕</button>
        </div>
        ${appSettingsBody(a, 'sheet')}
      </div>
    </div>`;
}

/* ---------- mount ---------- */

function screenHTML() {
  switch (S.mode) {
    case 'classic': return classic();
    case 'dashboard': return dashboard();
    case 'pro': return pro();
    case 'settings': return settingsBody('pro');
    default: return springboard();
  }
}

function render() {
  const wrap = $('#screen-body');
  const dark = S.mode !== 'classic';
  wrap.innerHTML = screenHTML();
  document.querySelectorAll('[data-mode]').forEach(b =>
    b.classList.toggle('on', b.dataset.mode === S.mode));
  const sb = $('.statusbar');
  if (sb) sb.classList.toggle('dark-ink', !dark);
  const t = $('#toast-slot');
  t.innerHTML = S.toast ? `<div class="toast">${S.toast}</div>` : '';

  const spotInput = $('#spot-input');
  if (spotInput) {
    spotInput.focus();
    spotInput.setSelectionRange(spotInput.value.length, spotInput.value.length);
    spotInput.addEventListener('input', e => {
      S.query = e.target.value;
      const at = e.target.selectionStart;
      render();
      const n = $('#spot-input');
      if (n) { n.focus(); n.setSelectionRange(at, at); }
    });
  }
  const proInput = $('#pro-input');
  if (proInput) {
    proInput.addEventListener('input', e => {
      S.filter = e.target.value;
      const at = e.target.selectionStart;
      render();
      const n = $('#pro-input');
      if (n) { n.focus(); n.setSelectionRange(at, at); }
    });
  }
}

/* one delegated handler for the whole phone */
document.addEventListener('click', ev => {
  const hit = ev.target.closest('[data-act]');
  if (!hit) {
    if (S.ctx && !ev.target.closest('.ctx')) { S.ctx = null; render(); }
    return;
  }
  const act = hit.dataset.act;
  const [verb, arg] = act.split(':');

  switch (verb) {
    case 'page': S.page = +arg; S.ctx = null; break;
    case 'spot': S.spot = true; break;
    case 'spot-close': S.spot = false; S.query = ''; break;
    case 'unlock': S.unlocked = true; toast('Face ID verified · hidden apps unlocked'); return;
    case 'run': {
      const a = [...APPS, ...HIDDEN].find(x => x.id === arg);
      S.ctx = null;
      toast(`Running ${a ? a.name : arg}…`);
      return;
    }
    case 'settings': S.sheet = arg; S.ctx = null; break;
    case 'sheet-close': S.sheet = null; break;
    case 'uninstall': S.sheet = null; S.ctx = null; toast('Uninstalled (mock)'); return;
    case 'mode': S.mode = arg; S.ctx = null; S.sheet = null; S.filter = ''; S.query = ''; S.spot = false; break;
    case 'layout': S.layout = arg; break;
    case 'dash': S.section = arg; break;
    case 'pro': S.proSection = arg; S.detail = null; break;
    case 'pro-select': S.detail = S.detail === arg ? null : arg; break;
    case 'detail-close': S.detail = null; break;
    case 'toast': toast(arg); return;
    default: break;
  }
  render();
});

/* long press / right click -> context menu */
document.addEventListener('contextmenu', ev => {
  const target = ev.target.closest('[data-ctx]');
  if (!target) return;
  ev.preventDefault();
  const rect = screen().getBoundingClientRect();
  S.ctx = {
    id: target.dataset.ctx,
    x: Math.min(ev.clientX - rect.left, rect.width - 240),
    y: Math.min(ev.clientY - rect.top, rect.height - 260)
  };
  render();
});

let pressTimer;
document.addEventListener('pointerdown', ev => {
  const target = ev.target.closest('[data-ctx]');
  if (!target) return;
  pressTimer = setTimeout(() => {
    const rect = screen().getBoundingClientRect();
    const t = target.getBoundingClientRect();
    S.ctx = {
      id: target.dataset.ctx,
      x: Math.min(t.left - rect.left, rect.width - 240),
      y: Math.min(t.bottom - rect.top + 6, rect.height - 260)
    };
    render();
  }, 480);
});
['pointerup', 'pointercancel', 'pointermove'].forEach(e =>
  document.addEventListener(e, () => clearTimeout(pressTimer)));

/* double click = app settings (SpringBoard) */
document.addEventListener('dblclick', ev => {
  const target = ev.target.closest('[data-ctx]');
  if (!target) return;
  if (S.mode !== 'springboard') return;
  S.ctx = null;
  S.sheet = target.dataset.ctx;
  render();
});

document.addEventListener('keydown', ev => {
  if (ev.key === 'Escape') {
    if (S.ctx) S.ctx = null;
    else if (S.sheet) S.sheet = null;
    else if (S.spot) { S.spot = false; S.query = ''; }
    else if (S.detail) S.detail = null;
    render();
  }
});

/* left rail mode buttons */
document.querySelectorAll('[data-mode]').forEach(b => {
  b.addEventListener('click', () => {
    S.mode = b.dataset.mode;
    S.ctx = null; S.sheet = null; S.spot = false; S.detail = null;
    S.filter = ''; S.query = '';
    render();
  });
});

render();
