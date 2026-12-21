/* Graphics level for Naadam Chaos, shared by the start screen, archery and the wrestling game:
   'low'    weak laptops and phones: no shadows, less grass and crowd, smaller 3D picture
   'medium' most laptops
   'high'   strong computers: everything on
   The choice is saved in localStorage.ncGfx. ?gfx=low|medium|high in the address wins (the old
   ?fast=1 means low). Nothing saved yet: we guess from the device the first time. */
(function () {
  var LEVELS = ['low', 'medium', 'high'];

  function saved(v) {
    try {
      if (v === undefined) return localStorage.ncGfx || '';
      localStorage.ncGfx = v;
    } catch (e) { /* private mode: nothing is saved */ }
    return '';
  }

  // Try a WebGL context on a spare canvas: null = not available, else the graphics card's name.
  function probe(kind) {
    try {
      var c = document.createElement('canvas');
      var gl = c.getContext(kind);
      if (!gl) return null;
      var info = gl.getExtension('WEBGL_debug_renderer_info');
      var name = String(info ? gl.getParameter(info.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER));
      var lose = gl.getExtension('WEBGL_lose_context');
      if (lose) lose.loseContext();
      return name;
    } catch (e) {
      return null;
    }
  }

  var cache = {};
  function card(kind) {
    if (!(kind in cache)) cache[kind] = probe(kind);
    return cache[kind];
  }

  function guess() {
    var gpu = card('webgl2');
    if (gpu === null) gpu = card('webgl');
    if (gpu === null) return 'low';
    if (/swiftshader|llvmpipe|software|basic render/i.test(gpu)) return 'low';
    var ua = navigator.userAgent || '';
    var phone = /Android|iPhone|iPad|iPod|Mobile/i.test(ua) ||
      (matchMedia('(pointer: coarse)').matches && !matchMedia('(any-pointer: fine)').matches);
    var memory = navigator.deviceMemory || 8;          // GB, Chrome and Edge only
    var cores = navigator.hardwareConcurrency || 8;
    if (phone || memory <= 4 || cores <= 4) return 'low';
    if (/intel|mali|adreno|powervr|vivante|videocore/i.test(gpu)) return 'medium';   // built-in graphics
    return 'high';
  }

  function fromAddress() {
    var q = new URLSearchParams(location.search);
    var g = (q.get('gfx') || '').toLowerCase();
    if (LEVELS.indexOf(g) >= 0) return g;
    if (q.get('fast') === '1') return 'low';
    return '';
  }

  window.ncGfx = {
    LEVELS: LEVELS,
    get: function () {
      var a = fromAddress();
      if (a) return a;
      var s = saved();
      return LEVELS.indexOf(s) >= 0 ? s : guess();
    },
    isAuto: function () { return !fromAddress() && LEVELS.indexOf(saved()) < 0; },
    set: function (level) {
      if (LEVELS.indexOf(level) < 0) return;
      saved(level);
      try {   // drop ?gfx= / ?fast= from the address, so a reload keeps the new choice
        var u = new URL(location.href);
        if (u.searchParams.has('gfx') || u.searchParams.has('fast')) {
          u.searchParams.delete('gfx');
          u.searchParams.delete('fast');
          history.replaceState(null, '', u.pathname + (u.search ? u.search : '') + u.hash);
        }
      } catch (e) { /* old browser: the address keeps its query */ }
    },
    webgl2: function () { return card('webgl2') !== null; },
    webgl: function () { return card('webgl2') !== null || card('webgl') !== null; },
    gpu: function () { return card('webgl2') || card('webgl') || ''; }
  };
})();

/* Full screen for the games (wrestling and archery).
   Browsers only allow full screen right after a tap, click or key, so ncScreen.auto() asks on the
   first one. If the player leaves full screen on purpose, a small "Full screen" button brings it back.
   On phones it also turns the game sideways (Android). iPhone Safari has no full screen for web pages:
   there we explain "Add to Home Screen", which opens the game full screen from then on. */
(function () {
  var d = document, de = d.documentElement;
  function isFull() { return !!(d.fullscreenElement || d.webkitFullscreenElement); }
  function standalone() {
    return navigator.standalone === true || matchMedia('(display-mode: fullscreen), (display-mode: standalone)').matches;
  }
  var touchy = matchMedia('(pointer: coarse)').matches;
  var iOS = /iPhone|iPod/.test(navigator.userAgent || '');
  var probe = null;

  var S = window.ncScreen = {
    can: function () { return !!(de.requestFullscreen || de.webkitRequestFullscreen); },
    isFull: isFull,
    full: function () {
      if (isFull() || standalone()) return Promise.resolve(true);
      var f = de.requestFullscreen || de.webkitRequestFullscreen;
      if (!f) return Promise.resolve(false);
      var done = function () {
        var o = screen.orientation;
        if (touchy && o && o.lock) o.lock('landscape').catch(function () {});
        return true;
      };
      try {
        return Promise.resolve(f.call(de, { navigationUI: 'hide' })).then(done, function () { return false; });
      } catch (e) {
        return Promise.resolve(false);
      }
    },
    // the parts of the screen a notch or rounded corner covers, as fractions of the window: [left, top, right, bottom]
    safe: function () {
      if (!probe) {
        probe = d.createElement('div');
        probe.style.cssText = 'position:fixed;inset:0;visibility:hidden;pointer-events:none;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)';
        d.body.appendChild(probe);
      }
      var c = getComputedStyle(probe), w = innerWidth || 1, h = innerHeight || 1;
      return [parseFloat(c.paddingLeft) / w, parseFloat(c.paddingTop) / h, parseFloat(c.paddingRight) / w, parseFloat(c.paddingBottom) / h];
    },
    // ask for full screen on the first tap, click or key on this page; phones held upright get a "turn sideways" card
    auto: function () {
      var entered = false, left = false, btn = null, tipShown = false;
      var css = d.createElement('style');
      css.textContent =
        '.nc-fs{position:fixed;z-index:40;top:calc(10px + env(safe-area-inset-top));right:calc(var(--nc-fs-right,12px) + env(safe-area-inset-right));' +
        'font:700 15px "Alegreya Sans",system-ui,sans-serif;color:#fff3de;background:rgba(22,12,8,.85);border:2px solid #5a3a28;border-radius:8px;padding:6px 12px;cursor:pointer}' +
        '.nc-fs:hover{border-color:#ffb400}.nc-fs:focus-visible{outline:3px solid #ffb400;outline-offset:2px}' +
        '.nc-tip{position:fixed;z-index:41;left:50%;bottom:calc(16px + env(safe-area-inset-bottom));transform:translateX(-50%);max-width:min(92vw,460px);' +
        'font:600 15px/1.4 "Alegreya Sans",system-ui,sans-serif;color:#fff3de;background:rgba(22,12,8,.92);border:2px solid #ffb400;border-radius:10px;padding:10px 14px;text-align:center}' +
        '#nc-rotate{position:fixed;inset:0;z-index:60;display:none;place-items:center;text-align:center;background:#160c08;color:#fff3de;' +
        'font:700 20px/1.4 "Alegreya Sans",system-ui,sans-serif;padding:24px}' +
        '#nc-rotate i{display:block;width:44px;height:74px;margin:0 auto 18px;border:4px solid #ffb400;border-radius:10px;animation:nc-turn 2s ease-in-out infinite}' +
        '@keyframes nc-turn{0%,25%{transform:rotate(0)}65%,100%{transform:rotate(-90deg)}}' +
        '@media (prefers-reduced-motion:reduce){#nc-rotate i{animation:none;transform:rotate(-90deg)}}' +
        '@media (orientation:portrait) and (pointer:coarse) and (max-width:900px){#nc-rotate{display:grid}}';
      d.head.appendChild(css);
      var rot = d.createElement('div');
      rot.id = 'nc-rotate';
      rot.innerHTML = '<div><i aria-hidden="true"></i>Turn your phone sideways to play.</div>';
      d.body.appendChild(rot);
      function button(show) {
        if (!btn) {
          btn = d.createElement('button');
          btn.className = 'nc-fs';
          btn.type = 'button';
          btn.textContent = 'Full screen';
          btn.title = 'Play in full screen';
          btn.addEventListener('click', function (e) { e.stopPropagation(); left = false; S.full(); btn.blur(); });
          d.body.appendChild(btn);
        }
        btn.hidden = !show;
      }
      function tip() {   // iPhone: no full screen for web pages
        if (tipShown || !iOS || standalone()) return;
        tipShown = true;
        try { if (localStorage.ncFsTip) return; localStorage.ncFsTip = '1'; } catch (e) { /* private mode */ }
        var t = d.createElement('div');
        t.className = 'nc-tip';
        t.setAttribute('role', 'status');
        t.textContent = 'Full screen on iPhone: tap Share, then "Add to Home Screen", and play from the new icon.';
        t.addEventListener('click', function () { t.remove(); });
        d.body.appendChild(t);
        setTimeout(function () { t.remove(); }, 9000);
      }
      d.addEventListener('fullscreenchange', function () {
        if (isFull()) { entered = true; button(false); }
        else if (entered) { left = true; button(true); }
      });
      function go(e) {
        if (e.type === 'keydown' && (e.key === 'Escape' || e.repeat)) return;
        if (!S.can()) { tip(); return; }
        if (!left && !isFull()) S.full();
      }
      ['pointerup', 'touchend', 'mousedown', 'keydown'].forEach(function (ev) { d.addEventListener(ev, go, true); });
    }
  };
})();
