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
