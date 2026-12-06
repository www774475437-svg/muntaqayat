// «ثبّت التطبيق»: a thin bar at the top of the site for iPhone visitors, leading to Apple's store.
// Safari shows Apple's own bar (the apple-itunes-app tag); this one is for the other iPhone browsers.
(function () {
  try {
    var ua = navigator.userAgent || '';
    var ios = /iPhone|iPad|iPod/.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    if (!ios) return;
    if (window.navigator.standalone) return;
    var safari = /Safari\//.test(ua) && !/CriOS|FxiOS|EdgiOS|OPiOS|GSA\//.test(ua);
    if (safari) return;
    var KEY = 'installBarClosed', closed = 0;
    try { closed = +localStorage.getItem(KEY) || 0; } catch (e) {}
    if (Date.now() - closed < 7 * 864e5) return;
    var bar = document.createElement('div');
    bar.setAttribute('dir', 'rtl');
    bar.style.cssText = 'position:fixed;top:0;left:0;right:0;z-index:99;display:flex;align-items:center;gap:10px;' +
      'padding:8px 12px;background:#111B2E;color:#F3E6C4;font:15px -apple-system,sans-serif;box-shadow:0 1px 6px rgba(0,0,0,.3)';
    var x = document.createElement('button');
    x.textContent = '✕';
    x.setAttribute('aria-label', 'إغلاق');
    x.style.cssText = 'background:none;border:0;color:#F3E6C4;font-size:17px;padding:4px 6px';
    var t = document.createElement('span');
    t.textContent = 'منتقيات الشعر على الآيفون';
    t.style.cssText = 'flex:1';
    var a = document.createElement('a');
    a.href = 'https://apps.apple.com/app/id6840247268';
    a.textContent = 'ثبّت التطبيق';
    a.style.cssText = 'background:#C9A24B;color:#111B2E;font-weight:700;text-decoration:none;padding:7px 14px;border-radius:16px';
    x.onclick = function () { bar.remove(); try { localStorage.setItem(KEY, String(Date.now())); } catch (e) {} };
    bar.appendChild(x); bar.appendChild(t); bar.appendChild(a);
    (document.body || document.documentElement).appendChild(bar);
  } catch (e) {}
})();
