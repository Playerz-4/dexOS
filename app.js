const apps = [
  { name: 'Firefox', category: 'Internet', short: 'F', color: 'linear-gradient(140deg, #ffbd42, #ff6747 52%, #a845e9)' },
  { name: 'Files', category: 'Productivity', short: '▰', color: 'linear-gradient(140deg, #52c8ff, #287cda)' },
  { name: 'Terminal', category: 'System', short: '>_', color: 'linear-gradient(140deg, #344662, #17243b)' },
  { name: 'Settings', category: 'System', short: '⚙', color: 'linear-gradient(140deg, #899bb9, #596c8c)' },
  { name: 'Software', category: 'System', short: '▣', color: 'linear-gradient(140deg, #50e3d0, #148fae)' },
  { name: 'Mail', category: 'Productivity', short: '✉', color: 'linear-gradient(140deg, #79caff, #536fe4)' },
  { name: 'Calendar', category: 'Productivity', short: '▦', color: 'linear-gradient(140deg, #ff8d87, #db4c78)' },
  { name: 'Notes', category: 'Productivity', short: '≡', color: 'linear-gradient(140deg, #ffda76, #f09a42)' },
];

let notifications = [
  { id: 1, app: 'Mail', glyph: '✉', color: 'linear-gradient(140deg,#54c8ff,#426cde)', title: 'Welcome to DexOS', body: 'Your Dexium workspace is ready to explore.', time: 'Just now' },
  { id: 2, app: 'Calendar', glyph: '▦', color: 'linear-gradient(140deg,#ff9c7c,#dc5488)', title: 'Design sync', body: 'A reminder for your 2:00 PM planning session.', time: '12 min ago' },
];

const providers = {
  google: { label: 'Google', url: 'https://www.google.com/search?q=' },
  bing: { label: 'Bing', url: 'https://www.bing.com/search?q=' },
  duckduckgo: { label: 'DuckDuckGo', url: 'https://duckduckgo.com/?q=' },
};

const searchPanel = document.querySelector('#search-panel');
const searchInput = document.querySelector('#search-input');
const appGrid = document.querySelector('#app-grid');
const notificationList = document.querySelector('#notification-list');
const appsEmpty = document.querySelector('#apps-empty');
const notificationsEmpty = document.querySelector('#notifications-empty');
const notificationCount = document.querySelector('#notification-count');
const webButton = document.querySelector('#web-search-button');
const webHint = document.querySelector('#web-hint');
const toast = document.querySelector('#toast');
let activeProvider = 'google';
try { activeProvider = localStorage.getItem('dexium-provider') || 'google'; } catch (_) { /* private mode */ }
let activeFilter = 'all';
let toastTimer;

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (char) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[char]);
}

function showToast(message) {
  toast.textContent = message;
  toast.classList.add('show');
  window.clearTimeout(toastTimer);
  toastTimer = window.setTimeout(() => toast.classList.remove('show'), 2600);
}

function openSearch(focus = true) {
  closeStart();
  searchPanel.classList.add('is-open');
  searchPanel.setAttribute('aria-hidden', 'false');
  document.querySelector('#open-search').setAttribute('aria-expanded', 'true');
  if (focus) window.setTimeout(() => searchInput.focus(), 60);
}

function closeSearch() {
  searchPanel.classList.remove('is-open');
  searchPanel.setAttribute('aria-hidden', 'true');
  document.querySelector('#open-search').setAttribute('aria-expanded', 'false');
}

function openStart() {
  closeSearch();
  document.querySelector('#quick-settings').hidden = true;
  const panel = document.querySelector('#start-panel');
  panel.hidden = false;
  requestAnimationFrame(() => panel.classList.add('is-open'));
  panel.setAttribute('aria-hidden', 'false');
  document.querySelector('#open-start').setAttribute('aria-expanded', 'true');
}

function closeStart() {
  const panel = document.querySelector('#start-panel');
  if (!panel) return;
  panel.classList.remove('is-open');
  panel.hidden = true;
  panel.setAttribute('aria-hidden', 'true');
  document.querySelector('#open-start').setAttribute('aria-expanded', 'false');
}

function renderApps() {
  const query = searchInput.value.trim().toLocaleLowerCase();
  const matches = apps.filter((app) => app.name.toLocaleLowerCase().includes(query));
  appGrid.innerHTML = matches.map((app) => `
    <button class="app-card" type="button" data-app="${escapeHtml(app.name)}" aria-label="Open ${escapeHtml(app.name)}">
      <span class="app-icon" style="background:${app.color}">${escapeHtml(app.short)}</span>
      <span class="app-name">${escapeHtml(app.name)}</span>
    </button>`).join('');
  appsEmpty.hidden = matches.length > 0;
  appGrid.querySelectorAll('[data-app]').forEach((button) => {
    button.addEventListener('click', () => showToast(`${button.dataset.app} is pinned in this Dexium prototype.`));
  });

  const dock = document.querySelector('#dock-apps');
  dock.innerHTML = apps.slice(0, 5).map((app) => `
    <button class="dock-app" type="button" title="${escapeHtml(app.name)}" aria-label="Open ${escapeHtml(app.name)}">
      <span class="app-icon" style="background:${app.color}">${escapeHtml(app.short)}</span>
    </button>`).join('');
  dock.querySelectorAll('.dock-app').forEach((button, index) => {
    button.addEventListener('click', () => showToast(`${apps[index].name} would launch from the installed DexOS desktop.`));
  });
}

function renderStartApps(category = 'All') {
  const matches = category === 'All' ? apps : apps.filter((app) => app.category === category);
  const startGrid = document.querySelector('#start-app-grid');
  startGrid.innerHTML = matches.map((app) => `
    <button class="start-app-card" type="button" data-start-app="${escapeHtml(app.name)}">
      <span class="app-icon" style="background:${app.color}">${escapeHtml(app.short)}</span>
      <span class="start-app-copy"><b>${escapeHtml(app.name)}</b><small>${escapeHtml(app.category)}</small></span>
    </button>`).join('');
  startGrid.querySelectorAll('[data-start-app]').forEach((button) => {
    button.addEventListener('click', () => {
      closeStart();
      showToast(`${button.dataset.startApp} would launch from the installed DexOS desktop.`);
    });
  });
}

function renderNotifications() {
  const query = searchInput.value.trim().toLocaleLowerCase();
  const matches = notifications.filter((item) => `${item.app} ${item.title} ${item.body}`.toLocaleLowerCase().includes(query));
  notificationList.innerHTML = matches.map((item) => `
    <article class="notification-card">
      <span class="notification-icon" style="background:${item.color}" aria-hidden="true">${escapeHtml(item.glyph)}</span>
      <div class="notification-copy">
        <p class="notification-title">${escapeHtml(item.title)}</p>
        <p class="notification-body">${escapeHtml(item.body)}</p>
        <span class="notification-time">${escapeHtml(item.time)} · ${escapeHtml(item.app)}</span>
      </div>
      <button class="dismiss-notice" type="button" aria-label="Dismiss ${escapeHtml(item.title)}" data-dismiss="${item.id}">×</button>
    </article>`).join('');
  notificationsEmpty.hidden = matches.length > 0;
  notificationCount.textContent = String(notifications.length);
  notificationCount.hidden = notifications.length === 0;
  notificationList.querySelectorAll('[data-dismiss]').forEach((button) => {
    button.addEventListener('click', () => {
      notifications = notifications.filter((item) => item.id !== Number(button.dataset.dismiss));
      renderNotifications();
    });
  });
}

function updateWebSearch() {
  const provider = providers[activeProvider] || providers.google;
  const query = searchInput.value.trim();
  webButton.querySelector('span').textContent = `Search ${provider.label}`;
  webButton.disabled = !query;
  webButton.setAttribute('aria-label', query ? `Search ${provider.label} for ${query}` : `Type a search to use ${provider.label}`);
  webHint.textContent = query
    ? `Search “${query}” with ${provider.label}. Live results open in your browser (Firefox if it is your default).`
    : 'Type a query, choose a provider, and open live results in your browser.';
}

function renderSearch() {
  renderApps();
  renderNotifications();
  updateWebSearch();
}

function setFilter(filter) {
  activeFilter = filter;
  document.querySelectorAll('.filter-chip').forEach((button) => {
    const selected = button.dataset.filter === filter;
    button.classList.toggle('selected', selected);
    button.setAttribute('aria-selected', String(selected));
  });
  document.querySelector('#pinned-section').hidden = !['all', 'apps'].includes(filter);
  document.querySelector('#notifications-section').hidden = !['all', 'notifications'].includes(filter);
  document.querySelector('#web-section').hidden = !['all', 'web'].includes(filter);
}

document.querySelector('#open-start').addEventListener('click', () => {
  if (document.querySelector('#start-panel').classList.contains('is-open')) closeStart();
  else openStart();
});
document.querySelector('#close-start').addEventListener('click', closeStart);
document.querySelectorAll('.start-category').forEach((button) => {
  button.addEventListener('click', () => {
    document.querySelectorAll('.start-category').forEach((categoryButton) => {
      const selected = categoryButton === button;
      categoryButton.classList.toggle('active', selected);
      categoryButton.setAttribute('aria-selected', String(selected));
    });
    renderStartApps(button.dataset.category);
  });
});
document.querySelectorAll('[data-recent]').forEach((button) => {
  button.addEventListener('click', () => {
    closeStart();
    showToast(`${button.dataset.recent} would open from Recent.`);
  });
});
document.querySelectorAll('[data-system-action]').forEach((button) => {
  button.addEventListener('click', () => showToast(`${button.dataset.systemAction} controls are a UI preview only.`));
});

document.querySelector('#open-search').addEventListener('click', () => {
  if (searchPanel.classList.contains('is-open')) searchInput.focus();
  else openSearch();
});
document.querySelector('#close-search').addEventListener('click', closeSearch);
document.querySelector('#search-form').addEventListener('submit', (event) => {
  event.preventDefault();
  runWebSearch();
});
searchInput.addEventListener('input', () => {
  renderSearch();
  if (searchInput.value.trim()) setFilter('all');
});
document.querySelectorAll('.filter-chip').forEach((button) => {
  button.addEventListener('click', () => setFilter(button.dataset.filter));
});
document.querySelectorAll('.provider-chip').forEach((button) => {
  button.addEventListener('click', () => {
    activeProvider = button.dataset.provider;
    try { localStorage.setItem('dexium-provider', activeProvider); } catch (_) { /* private mode */ }
    document.querySelectorAll('.provider-chip').forEach((chip) => chip.classList.toggle('active', chip === button));
    updateWebSearch();
  });
});

function runWebSearch() {
  const query = searchInput.value.trim();
  if (!query) {
    searchInput.focus();
    return;
  }
  const provider = providers[activeProvider] || providers.google;
  window.open(provider.url + encodeURIComponent(query), '_blank', 'noopener,noreferrer');
  showToast(`Opening ${provider.label} results in your browser.`);
}
webButton.addEventListener('click', runWebSearch);

document.querySelector('#clear-notifications').addEventListener('click', () => {
  notifications = [];
  renderNotifications();
  showToast('Notifications cleared.');
});
document.querySelector('#edit-pins').addEventListener('click', () => showToast('Pinned-app editing is planned for a later Dexium build.'));

document.querySelector('#tray-button').addEventListener('click', () => {
  closeSearch();
  closeStart();
  const panel = document.querySelector('#quick-settings');
  panel.hidden = !panel.hidden;
});
document.querySelector('#close-settings').addEventListener('click', () => {
  document.querySelector('#quick-settings').hidden = true;
});
document.querySelectorAll('.setting-tile').forEach((button) => {
  button.addEventListener('click', () => {
    button.classList.toggle('enabled');
    const state = button.classList.contains('enabled');
    button.querySelector('small').textContent = state ? 'On' : 'Off';
  });
});

document.addEventListener('keydown', (event) => {
  if ((event.ctrlKey || event.metaKey) && event.code === 'Space') {
    event.preventDefault();
    openSearch();
  } else if (event.altKey && event.key === 'F1') {
    event.preventDefault();
    openStart();
  } else if (event.key === 'Escape') {
    closeSearch();
    closeStart();
    document.querySelector('#quick-settings').hidden = true;
  }
});
document.addEventListener('pointerdown', (event) => {
  const insideDock = document.querySelector('.flow-dock').contains(event.target);
  if (!searchPanel.contains(event.target) && !document.querySelector('#start-panel').contains(event.target) && !insideDock) {
    closeSearch();
    closeStart();
  }
});

function updateClock() {
  document.querySelector('#tray-clock').textContent = new Intl.DateTimeFormat(undefined, { hour: 'numeric', minute: '2-digit' }).format(new Date());
}

document.querySelectorAll('.provider-chip').forEach((button) => button.classList.toggle('active', button.dataset.provider === activeProvider));
renderSearch();
renderStartApps();
setFilter(activeFilter);
updateClock();
window.setInterval(updateClock, 30_000);
window.setTimeout(() => searchInput.focus(), 220);
