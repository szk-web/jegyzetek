/* Megoldás összeállítása: a kitöltött blokkokból egy megoldas.txt készül, csak a bekapcsolt lehetőségekkel.
   Internet nélkül, fájlból megnyitva is működik. Az adatok csak ebben a böngészőben vannak. */
(function () {
  'use strict';
  var KULCS = 'megoldas', DB = 5, adat = { f: 0, nev: '', t: ['', '', '', '', ''] }, menti = true, elozo = null;

  function be() {
    try { var x = JSON.parse(localStorage.getItem(KULCS) || 'null'); if (x && x.t && x.t.length === DB) adat = x; } catch (e) { menti = false; }
  }
  function ki() {
    try { localStorage.setItem(KULCS, JSON.stringify(adat)); menti = true; } catch (e) { menti = false; }
  }

  /* ---------- a blokk szövege soronként: melyik lehetőséghez tartozik, melyik a másoláshoz kellő keret ---------- */
  function sorok(pre) {
    var L = [], a;
    function uj() { a = { s: '', b: false, o: false }; L.push(a); }
    uj();
    (function jar(n, b, o) {
      [].forEach.call(n.childNodes, function (c) {
        if (c.nodeType === 3) {
          c.data.replace(/\u00a0/g, ' ').replace(/\r/g, '').split('\n').forEach(function (d, i) {
            if (i) uj();
            a.s += d; if (d && b) a.b = true; if (o) a.o = true;
          });
          return;
        }
        if (c.nodeType !== 1) return;
        if (c.nodeName === 'BR') { uj(); return; }
        if (c.classList.contains('kap')) return;
        if (c.classList.contains('jel')) return;
        jar(c, b || c.classList.contains('burok'), o || c.classList.contains('opt'));
      });
    })(pre, false, false);
    return L;
  }

  function szkript(blk) { // Bash- és PowerShell-sablon: csak az marad, ami a kitöltött változókkal lefut (szukito.js)
    var L = sorok(blk.querySelector('pre')), t = L.filter(function (x) { return !x.b; }).map(function (x) { return x.s; }).join('\n').replace(/^\n+|\s+$/g, '');
    var burok = L.filter(function (x) { return x.b; }).map(function (x) { return x.s; }).join('\n'), ps = /^#?\$[A-Z][A-Z0-9_]*=/m.test(t), m = /([\w-]+\.(?:sh|ps1))/.exec(burok);
    try { t = window.szukit(t, ps ? 'ps' : 'bash'); } catch (e) { if (window.console) console.warn('Teljes szkript kerül be:', e.message); }
    if (m) t = t.replace(/^((?:#!.*\n)?# .*)$/m, '$1\n# Futtatás: ' + (ps ? 'rendszergazdai PowerShell: Set-ExecutionPolicy Bypass -Scope Process -Force; .\\' : /sudo/.test(burok) ? 'sudo bash ' : /AZURE/.test((blk.querySelector('.lab span') || blk).textContent) ? 'Azure Cloud Shell: bash ' : 'AWS CloudShell: bash ') + m[1]);
    return t;
  }

  function sqlSablon(blk) { // SQL-sablon: a kikapcsolt sorok és a magyarázatok nélkül
    var ki = [], c = blk.querySelector('.lab span');
    sorok(blk.querySelector('pre')).forEach(function (x) {
      var s = x.s.replace(/\s+$/, '');
      if (/^\s*-- /.test(s) && x.o) return;
      if (/^\s*-- =+ /.test(s)) return;
      if (!/^\s*-- /.test(s)) s = s.replace(/\s{2,}-- .*$/, '').replace(/\s+$/, '');
      ki.push(s);
    });
    for (var i = 0; i < ki.length; i++) { // WHERE 1 = 1 + AND feltétel -> WHERE feltétel
      if (/^\s*WHERE 1 = 1\s*;?$/.test(ki[i])) {
        var m = i + 1 < ki.length && /^\s*AND (.*)$/.exec(ki[i + 1]);
        if (m) ki.splice(i, 2, ki[i].replace(/1 = 1.*$/, '') + m[1]); else if (!/;$/.test(ki[i])) { ki.splice(i, 1); i--; }
      }
    }
    var t = ki.join('\n').replace(/^SELECT\n((?:DISTINCT|TOP \([^)]*\)(?: PERCENT)?(?: WITH TIES)?)\n)?((?:DISTINCT|TOP \([^)]*\)(?: PERCENT)?(?: WITH TIES)?)\n)?[ \t]*/m, function (m, a, b) { return 'SELECT ' + (a ? a.trim() + ' ' : '') + (b ? b.trim() + ' ' : ''); });
    return '-- ' + (c ? c.textContent.replace(/^[^–]*– /, '') : 'SQL') + '\n' + t;
  }

  function szoveg(blk) {
    var pre = blk.querySelector('pre'), t;
    if (blk.classList.contains('pl')) t = '-- ' + blk.querySelector('.k').textContent.trim() + '\n' + sorok(pre).map(function (x) { return x.s; }).join('\n');
    else if (blk.classList.contains('sab') && blk.querySelector('.valt')) t = szkript(blk);
    else if (blk.classList.contains('sab')) t = sqlSablon(blk);
    else { var c = blk.querySelector('.lab span'); t = '# ' + (c ? c.textContent : '') + '\n' + sorok(pre).map(function (x) { return x.s; }).join('\n'); }
    return t.trim();
  }
  window.megoldasSzoveg = szoveg;

  /* ---------- a kész fájl ---------- */
  function egyben(csak) {
    var ma = new Date(), d = ma.getFullYear() + '-' + ('0' + (ma.getMonth() + 1)).slice(-2) + '-' + ('0' + ma.getDate()).slice(-2);
    var r = 'MEGOLDÁS' + (adat.nev ? ' - ' + adat.nev : '') + ' - ' + d + '\n';
    adat.t.forEach(function (t, i) {
      if (!t.trim() || (csak !== undefined && csak !== i)) return;
      r += '\n\n==================== ' + (i + 1) + '. FELADAT ====================\n\n' + t.trim() + '\n';
    });
    return r;
  }
  window.megoldasEgyben = egyben;
  function letolt(nev, t) {
    var a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob(['\ufeff' + t.replace(/\r?\n/g, '\r\n')], { type: 'text/plain;charset=utf-8' }));
    a.download = nev; document.body.appendChild(a); a.click(); a.remove();
    setTimeout(function () { URL.revokeObjectURL(a.href); }, 4000);
  }
  function masol(t, b) {
    var r = b.textContent;
    function ok() { b.textContent = 'Kimásolva'; setTimeout(function () { b.textContent = r; }, 1500); }
    function fb() { var a = document.createElement('textarea'); a.value = t; a.style.position = 'fixed'; a.style.opacity = '0'; (document.querySelector('dialog[open]') || document.body).appendChild(a); a.select(); try { document.execCommand('copy'); ok(); } catch (e) {} a.remove(); }
    try { navigator.clipboard.writeText(t).then(ok, fb); } catch (e) { fb(); }
  }

  /* ---------- megjelenés ---------- */
  var CSS = '.mg-sav{position:fixed;left:0;right:0;bottom:0;z-index:50;background:#111827;color:#fff;font:600 14px Segoe UI,Arial,sans-serif;display:flex;flex-wrap:wrap;gap:6px 10px;align-items:center;justify-content:center;padding:7px 12px}' +
    '.mg-sav button,.mg-ab button,.mg-nev input{font:600 14px Segoe UI,Arial,sans-serif;border-radius:6px;border:1px solid #6b7280;background:#1f2937;color:#fff;padding:5px 11px;cursor:pointer}.mg-sav button:hover,.mg-ab button:hover{border-color:#fff}' +
    '.mg-f{min-width:34px}.mg-f[aria-pressed=true]{background:#facc15!important;color:#111827!important;border-color:#facc15!important}.mg-sav .mg-fo,.mg-ab .mg-fo{background:#16a34a;border-color:#16a34a}' +
    '.mg-ab{border:0;border-radius:10px;padding:0;width:min(1000px,94vw);height:min(86vh,900px);box-shadow:0 10px 50px rgba(0,0,0,.4)}.mg-ab::backdrop{background:rgba(0,0,0,.45)}' +
    '.mg-b{display:flex;flex-direction:column;height:100%;box-sizing:border-box;padding:14px 16px;gap:10px;font:15px/1.45 Segoe UI,Arial,sans-serif;color:#1f2937;background:#fff}.mg-b h2{margin:0;background:none;padding:0;border:0;font-size:19px}.mg-b p{margin:0}' +
    '.mg-ab button{background:#fff;color:#1f2937;border-color:#9ca3af}.mg-ab button:hover{border-color:#2563eb}.mg-ab .mg-fo{color:#fff}.mg-r{display:flex;flex-wrap:wrap;gap:8px;align-items:center}.mg-r .t{margin-left:auto}' +
    '.mg-b textarea{flex:1;min-height:200px;width:100%;box-sizing:border-box;font:14px/1.5 Consolas,monospace;border:1px solid #9ca3af;border-radius:6px;padding:10px;white-space:pre;overflow:auto;resize:none}' +
    '.mg-nev input{background:#fff;color:#111827;border-color:#9ca3af;cursor:text;font-weight:400;width:220px}.mg-kis{font-size:13.5px;color:#4b5563}.mg-be{margin-left:6px;font:12px Segoe UI,sans-serif;border:1px solid #16a34a!important;background:#f0fdf4!important;color:#166534!important;border-radius:4px;padding:2px 9px;cursor:pointer;white-space:nowrap}' +
    '.mg-gomb{display:flex;gap:6px}.mg-sav :focus-visible,.mg-ab :focus-visible,.mg-be:focus-visible{outline:3px solid #60a5fa;outline-offset:1px}.pl .mg-gomb{padding:6px 8px;flex-direction:column}.pl .mg-gomb button{margin:0}body{padding-bottom:64px}@media print{.mg-sav,.mg-be{display:none}}';

  var sav, ab, mezo, info;
  function db(t) { return t.trim() ? t.trim().split('\n').length : 0; }
  function frissit() {
    [].forEach.call(document.querySelectorAll('.mg-f'), function (b) {
      var i = +b.getAttribute('data-f'); b.setAttribute('aria-pressed', String(i === adat.f)); b.title = (i + 1) + '. feladat: ' + (db(adat.t[i]) ? db(adat.t[i]) + ' sor' : 'üres');
      b.textContent = (i + 1) + (db(adat.t[i]) ? ' ✓' : '');
    });
    if (info) info.textContent = db(adat.t[adat.f]) ? db(adat.t[adat.f]) + ' sor' : 'üres';
    if (mezo && document.activeElement !== mezo) mezo.value = adat.t[adat.f];
    if (mezo) mezo.setAttribute('aria-label', (adat.f + 1) + '. feladat szövege');
  }
  function fgombok() { var h = ''; for (var i = 0; i < DB; i++) h += '<button type="button" class="mg-f" data-f="' + i + '"></button>'; return h; }
  function valt(e) { var b = e.target.closest('.mg-f'); if (!b) return false; be(); adat.f = +b.getAttribute('data-f'); ki(); if (mezo) mezo.blur(); frissit(); return true; }

  function tartalom(oldal) {
    var d = document.createElement('div'); d.className = 'mg-b'; if (oldal) d.style.cssText = 'height:auto;padding:0';
    d.innerHTML = (oldal ? '' : '<div class="mg-r"><h2>Megoldásom</h2><button type="button" class="t" data-m="zar">Bezárás</button></div>') +
      '<div class="mg-r"><span>Feladat:</span>' + fgombok() + '<label class="mg-nev t">Név: <input type="text" data-m="nev" autocomplete="off" placeholder="a fájl elejére kerül"></label></div>' +
      '<p class="mg-kis">Itt szabadon átírhatod és kiegészítheted. <span data-m="ment"></span></p>' +
      '<textarea spellcheck="false" ' + (oldal ? 'style="min-height:55vh"' : '') + '></textarea>' +
      '<div class="mg-r"><button type="button" class="mg-fo" data-m="txt">megoldas.txt letöltése</button><button type="button" data-m="kulon">Feladatonként külön txt</button><button type="button" data-m="mas">Az egész másolása</button><button type="button" class="t" data-m="torol">Ennek a feladatnak a törlése</button></div>';
    mezo = d.querySelector('textarea'); var nev = d.querySelector('[data-m=nev]'), torol = d.querySelector('[data-m=torol]');
    nev.value = adat.nev;
    d.querySelector('[data-m=ment]').textContent = menti ? 'Ebben a böngészőben magától megmarad, de a végén mindenképp töltsd le.' : 'Ez a böngésző nem menti el: töltsd le, mielőtt bezárod az oldalt.';
    mezo.addEventListener('input', function () { var f = adat.f; be(); adat.f = f; adat.t[f] = mezo.value; ki(); frissit(); });
    nev.addEventListener('input', function () { be(); adat.nev = nev.value.trim(); ki(); });
    d.addEventListener('click', function (e) {
      if (valt(e)) { torol.textContent = 'Ennek a feladatnak a törlése'; return; }
      var b = e.target.closest('button'); if (!b) return; var m = b.getAttribute('data-m');
      if (m !== 'torol') torol.textContent = 'Ennek a feladatnak a törlése';
      if (m === 'zar') ab.close();
      else if (m === 'txt') letolt('megoldas.txt', egyben());
      else if (m === 'kulon') adat.t.forEach(function (t, i) { if (t.trim()) setTimeout(function () { letolt((i + 1) + '_feladat.txt', egyben(i)); }, i * 350); });
      else if (m === 'mas') masol(egyben(), b);
      else if (m === 'torol') {
        if (!adat.t[adat.f].trim()) return;
        if (torol.textContent.indexOf('Biztos') === 0) { elozo = JSON.stringify(adat); adat.t[adat.f] = ''; ki(); mezo.value = ''; frissit(); torol.textContent = 'Ennek a feladatnak a törlése'; }
        else torol.textContent = 'Biztos? Még egy kattintás: ' + (adat.f + 1) + '. feladat törlése';
      }
    });
    return d;
  }
  function megnyit() {
    if (!ab) {
      ab = document.createElement('dialog'); ab.className = 'mg-ab'; ab.appendChild(tartalom(false)); document.body.appendChild(ab);
      ab.addEventListener('click', function (e) { if (e.target === ab) ab.close(); });
    }
    be(); frissit(); mezo.value = adat.t[adat.f]; ab.showModal(); mezo.scrollTop = mezo.scrollHeight;
  }

  function hozzaad(blk, b) {
    be(); elozo = JSON.stringify(adat);
    var f = adat.f, t = adat.t[f].trim(); adat.t[f] = (t ? t + '\n\n\n' : '') + szoveg(blk) + '\n'; ki(); frissit();
    b.textContent = 'Bekerült: ' + (f + 1) + '. feladat'; setTimeout(function () { b.textContent = '+ Megoldáshoz'; }, 1800);
    var v = sav.querySelector('[data-m=vissza]'); v.hidden = false; clearTimeout(v._t); v._t = setTimeout(function () { v.hidden = true; }, 12000);
  }

  function indul() {
    be();
    var st = document.createElement('style'); st.textContent = CSS; document.head.appendChild(st);
    var hely = document.getElementById('megoldas');
    if (hely) { hely.className = 'mg-ab'; hely.style.cssText = 'width:auto;height:auto;box-shadow:none'; hely.appendChild(tartalom(true)); mezo.value = adat.t[adat.f]; frissit(); }
    else {
      sav = document.createElement('div'); sav.className = 'mg-sav'; sav.setAttribute('role', 'region'); sav.setAttribute('aria-label', 'Megoldásom');
      sav.innerHTML = '<span>Megoldásom, feladat:</span>' + fgombok() + '<span data-m="info" style="font-weight:400;min-width:52px"></span><button type="button" data-m="vissza" hidden>Visszavonás</button><button type="button" data-m="nyit">Megnézem</button><button type="button" class="mg-fo" data-m="txt">megoldas.txt</button>';
      document.body.appendChild(sav); info = sav.querySelector('[data-m=info]');
      sav.addEventListener('click', function (e) {
        if (valt(e)) return; var b = e.target.closest('button'); if (!b) return; var m = b.getAttribute('data-m');
        if (m === 'nyit') megnyit(); else if (m === 'txt') { be(); letolt('megoldas.txt', egyben()); }
        else if (m === 'vissza' && elozo) { adat = JSON.parse(elozo); elozo = null; ki(); b.hidden = true; frissit(); }
      });
      [].forEach.call(document.querySelectorAll('.blk .lab button,.pl>button'), function (m) {
        var blk = m.closest('.blk,.pl'), g = document.createElement('span'), b = document.createElement('button'); g.className = 'mg-gomb';
        b.type = 'button'; b.className = 'mg-be'; b.textContent = '+ Megoldáshoz'; b.title = 'A kitöltött blokk bekerül a lent kiválasztott feladathoz (csak a bekapcsolt lehetőségekkel)';
        m.parentNode.insertBefore(g, m); g.appendChild(m); g.appendChild(b);
        b.addEventListener('click', function (e) { e.stopPropagation(); hozzaad(blk, b); });
      });
      frissit();
    }
    addEventListener('storage', function (e) { if (e.key === KULCS) { be(); frissit(); } });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', indul); else indul();
})();
