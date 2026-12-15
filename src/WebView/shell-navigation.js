// Injected into the Memories shell page (127.0.0.1 only). Hides Memories' own
// bottom bar in favour of Cloudroll's native one, reports navigation state to
// native code, and lets native tabs click Memories' hidden tab links so its
// own router logic runs unchanged. Nothing changes if Memories' bar isn't found.
(() => {
  if (location.hostname !== '127.0.0.1') return;

  const NATIVE_CLASS = 'cloudroll-native-nav';
  const style = document.createElement('style');
  style.textContent = `
    html.${NATIVE_CLASS} #mobile-nav { display: none !important; }
    /* On iPad, Memories also shows its desktop sidebar (Nextcloud's app navigation);
       the native tabs and header replace it, as on iPhone. */
    html.${NATIVE_CLASS} .app-navigation:has(> #app-navigation-vue) { display: none !important; }
    /* Let content run under the glass bar... */
    html.${NATIVE_CLASS} #app-content-vue > .router-outlet.has-nav { height: 100% !important; }
    /* ...while scrollers keep their last row reachable above it. */
    html.${NATIVE_CLASS} .recycler,
    html.${NATIVE_CLASS} .grid-recycler {
      padding-bottom: calc(78px + env(safe-area-inset-bottom)) !important;
      box-sizing: border-box;
    }
  `;

  const tabLinks = () => [...document.querySelectorAll('#mobile-nav a.mobile-bottom-bar-item')];

  const post = (state) => {
    window.webkit?.messageHandlers?.cloudroll?.postMessage({ method: 'navState', args: [JSON.stringify(state)] });
  };

  let lastReport = '';
  let scheduled = false;
  // Scrolling down a list shrinks the native bar, like iOS tab bars.
  let collapsed = false;
  let lastPath = location.pathname;
  // Memories' native mode drops its bar outside the main tabs (Archive, search, an album),
  // so the tabs seen last are kept and the native bars stay on those sub-pages.
  let tabs = [];
  const report = () => {
    scheduled = false;
    if (document.getElementById('mobile-nav')) {
      tabs = tabLinks().map((a) => ({ href: new URL(a.href).pathname, label: a.textContent.trim() }));
    }
    const enabled = tabs.length > 0;
    if (enabled && !style.isConnected) document.head.appendChild(style);
    document.documentElement.classList.toggle(NATIVE_CLASS, enabled);

    if (location.pathname !== lastPath) {
      lastPath = location.pathname;
      collapsed = false;
    }
    const header = enabled && !!document.getElementById('mobile-header');
    // Some Memories dialogs (e.g. search) don't add a URL fragment, so look for them too.
    // (Explore has a search field in the page itself, which is not a dialog.)
    const dialog = !!document.querySelector('.modal-mask');
    const json = JSON.stringify({ enabled, tabs, path: location.pathname, query: location.search.slice(1), hash: location.hash, collapsed, header, dialog });
    if (json === lastReport) return;
    lastReport = json;
    post(JSON.parse(json));
  };
  // DOM churn (e.g. the virtual scroller) is coalesced to one report per frame.
  const scheduleReport = () => {
    if (scheduled) return;
    scheduled = true;
    requestAnimationFrame(report);
  };

  for (const method of ['pushState', 'replaceState']) {
    const original = history[method];
    history[method] = function (...args) {
      const result = original.apply(this, args);
      scheduleReport();
      return result;
    };
  }
  // Scroll events don't bubble, so listen in the capture phase for Memories' scrollers.
  const anchors = new WeakMap();
  document.addEventListener('scroll', (event) => {
    const scroller = event.target;
    if (!(scroller instanceof Element) || !scroller.matches('.recycler, .grid-recycler')) return;
    const y = scroller.scrollTop;
    if (!anchors.has(scroller)) {
      anchors.set(scroller, y);
      return;
    }
    const anchor = anchors.get(scroller);
    if (Math.abs(y - anchor) < 12) return;
    anchors.set(scroller, y);
    const next = y > anchor && y > 60;
    if (next === collapsed) return;
    collapsed = next;
    scheduleReport();
  }, { capture: true, passive: true });

  window.__cloudrollExpandBar = () => {
    collapsed = false;
    scheduleReport();
  };

  addEventListener('popstate', scheduleReport);
  addEventListener('hashchange', scheduleReport);

  const start = () => {
    new MutationObserver(scheduleReport).observe(document.body, { childList: true, subtree: true });
    report();
  };
  if (document.readyState === 'loading') {
    addEventListener('DOMContentLoaded', start);
  } else {
    start();
  }

  window.__cloudrollSelectTab = (href) => {
    const link = tabLinks().find((a) => new URL(a.href).pathname === href);
    if (link) {
      link.click();
      return true;
    }
    if (!tabs.some((tab) => tab.href === href)) return false;
    // On a sub-page the hidden links are gone; replace the route like they do
    // (vue-router follows a popstate without state).
    history.replaceState(null, '', href);
    dispatchEvent(new PopStateEvent('popstate', { state: null }));
    return true;
  };

  // Opens a photo in the viewer from the timeline tab (a widget was tapped). Memories opens
  // the viewer for a `#v/<dayid>/<key>` fragment, the key being the file id.
  window.__cloudrollOpenPhoto = (dayid, fileid) => {
    const root = tabs.find((tab) => tab.href.endsWith('/'));
    if (!root) return false;
    const open = () => {
      location.hash = `#v/${dayid}/${fileid}`;
    };
    if (location.pathname === root.href) {
      open();
      return true;
    }
    window.__cloudrollSelectTab(root.href);
    const started = Date.now();
    const wait = setInterval(() => {
      const there = location.pathname === root.href;
      if (there || Date.now() - started > 5000) {
        clearInterval(wait);
        if (there) setTimeout(open, 300);
      }
    }, 100);
    return true;
  };
})();
