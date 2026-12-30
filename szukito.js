/* Szkript leszűkítése a kitöltött változókhoz: a kikapcsolt lehetőségek ágai kimaradnak, a bekapcsoltakról lekerül az "if".
   Bash és PowerShell. Amit nem ismer fel biztosan, azt változatlanul hagyja, így a szkript mindig ugyanazt csinálja. */
(function (G) {
  'use strict';

  /* ================= közös: törlés, beszúrás, sorok kiírása ================= */
  function Lap(s) {
    this.s = s; this.t = new Uint8Array(s.length + 1); this.be = {}; this.megj = []; this.ved = []; this.beljebb = []; this.naplo = []; this.hd = [];
  }
  Lap.prototype.torol = function (a, b) { if (b > a) this.naplo.push([a, b]); };
  Lap.prototype.vege = function (a, c) { this.hd.forEach(function (h) { if (h[0] >= a && h[0] < c && h[1] > c) c = h[1]; }); return c; };
  Lap.prototype.beszur = function (p, x) { this.naplo.push([p, p, x]); };
  Lap.prototype.jel = function () { return [this.naplo.length, this.beljebb.length]; };
  Lap.prototype.vissza = function (j) { this.naplo.length = j[0]; this.beljebb.length = j[1]; };
  Lap.prototype.kiir = function () {
    var s = this.s, t = this.t, be = {}, i, m = new Uint8Array(s.length + 1), v = new Uint8Array(s.length + 1), ki = [];
    this.naplo.forEach(function (x) {
      if (x.length === 3) { be[x[0]] = (be[x[0]] || '') + x[2]; return; }
      for (var k = x[0]; k < x[1]; k++) t[k] = 1;
    });
    this.megj.forEach(function (x) { for (var k = x[0]; k < x[1]; k++) m[k] = 1; });
    this.ved.forEach(function (x) { for (var k = x[0]; k < x[1]; k++) if (s[k] === '\n') v[k + 1] = 1; }); // a sor eleje idézőjelen belül van
    var a = 0, L = [];
    while (a <= s.length) {
      var b = s.indexOf('\n', a); if (b < 0) b = s.length;
      var r = '', volt = false, maradt = false, csakMegj = true, tor = 0, hossz = 0;
      for (i = a; i <= b; i++) {
        if (be[i] !== undefined) { r += be[i]; if (be[i].trim()) { maradt = true; csakMegj = false; } }
        if (i === b) break;
        var ures = /\s/.test(s[i]);
        if (!ures && !m[i]) { volt = true; csakMegj = false; if (!t[i]) maradt = true; }
        if (!ures) { hossz++; if (t[i]) tor++; }
        if (!t[i]) r += s[i];
      }
      var nyeltSor = b < s.length && t[b]; // a sortörés is törölve: a következő sor ehhez kapcsolódik
      L.push({ a: a, b: b, r: r, volt: volt, maradt: maradt, megj: !volt && hossz > 0, tor: hossz > 0 && tor === hossz, ures: hossz === 0, ved: !!v[a], kap: nyeltSor });
      a = b + 1;
    }
    // kijjebb húzás
    this.beljebb.forEach(function (x) {
      L.forEach(function (l) { if (l.a >= x[0] && l.a < x[1] && !l.ved) l.ki = (l.ki || 0) + x[2]; });
    });
    // összefűzött sorok (a sortörés törölve)
    var M = [];
    for (i = 0; i < L.length; i++) {
      var l = L[i];
      while (l.kap && i + 1 < L.length) {
        var k = L[++i]; l = { a: l.a, b: k.b, r: l.r + k.r, volt: l.volt || k.volt, maradt: l.maradt || k.maradt, megj: l.megj && k.megj, tor: l.tor && k.tor, ures: l.ures && k.ures, ved: l.ved, kap: k.kap, ki: l.ki };
      }
      if (l.ved) l.f = 'k'; else if (l.ures) l.f = 'b'; else if (l.megj) l.f = l.tor ? 'x' : 'c'; else l.f = l.maradt ? 'k' : 'x';
      M.push(l);
    }
    // a védett (idézőjelen belüli) sor akkor esik ki, ha teljesen törölve van és volt benne valami
    M.forEach(function (x) { if (x.ved && x.tor) x.f = 'x'; });
    for (i = 0; i < M.length; i++) M[i].be = M[i].r.length - M[i].r.replace(/^\s+/, '').length;
    // megjegyzés, amely után csak kiesett sorok vannak
    for (i = 0; i < M.length; i++) {
      if (M[i].f !== 'c') continue;
      var j = i; while (j + 1 < M.length && M[j + 1].f === 'c' && M[j + 1].be === M[i].be) j++;
      var kiesett = 0, marad = 0;
      for (k = j + 1; k < M.length; k++) {
        if (M[k].f === 'b' || M[k].f === 'c' && M[k].be <= M[i].be) break;
        if (M[k].f === 'x') kiesett++; else { marad++; break; }
      }
      if (kiesett && !marad) for (k = i; k <= j; k++) M[k].f = 'x';
      i = j;
    }
    M.forEach(function (x) {
      if (x.f === 'x') return;
      var r = x.r;
      if (!x.ved && x.ki) r = r.replace(new RegExp('^ {0,' + x.ki + '}'), '');
      if (x.f === 'b' && (!ki.length || ki[ki.length - 1] === '')) return;
      ki.push(r);
    });
    return ki.join('\n');
  };

  /* ================= Bash ================= */
  function bashElemez(s, lap) {
    var p = 0, n = s.length, var_ = [];
    function hiba(m) { throw new Error('bash-elemzés: ' + m + ' @' + s.slice(0, p).split('\n').length + ': ' + s.slice(p, p + 60).split('\n')[0]); }
    function ws() {
      for (;;) {
        var c = s[p];
        if (c === ' ' || c === '\t') p++;
        else if (c === '\\' && s[p + 1] === '\n') p += 2;
        else if (c === '#' && (p === 0 || /[\s;()&|]/.test(s[p - 1]))) { var a = p; while (p < n && s[p] !== '\n') p++; lap.megj.push([a, p]); }
        else return;
      }
    }
    function ujsor() {
      p++;
      while (var_.length) {
        var h = var_.shift(), a = p, sor, b;
        for (;;) {
          b = s.indexOf('\n', p); if (b < 0) b = n;
          sor = s.slice(p, b); if (h.min) sor = sor.replace(/^\t+/, '');
          if (sor === h.jel || p >= n) { h.a = a; h.b = p; lap.hd.push([h.hol, b]); p = Math.min(b + 1, n); break; }
          p = b + 1;
        }
        lap.ved.push([a - 1, p - 1]);
        if (!h.idez) { var ment = p; p = h.a; h.r = []; while (p < h.b) { if (s[p] === '\\') p += 2; else if (s[p] === '$') dollar(h.r, true); else if (s[p] === '`') vissza(h.r); else p++; } p = ment; }
      }
    }
    function urestol() { for (;;) { ws(); if (s[p] === '\n') ujsor(); else return; } }
    function egyes() { var a = p; p = s.indexOf("'", p + 1) + 1; if (!p) { p = a; hiba('nyitott aposztróf'); } if (s.slice(a, p).indexOf('\n') >= 0) lap.ved.push([a, p]); }
    function kettes(r) {
      var a = p; p++;
      while (p < n && s[p] !== '"') { if (s[p] === '\\') p += 2; else if (s[p] === '$') dollar(r, true); else if (s[p] === '`') vissza(r); else p++; }
      if (p >= n) { p = a; hiba('nyitott macskaköröm'); }
      p++; if (s.slice(a, p).indexOf('\n') >= 0) lap.ved.push([a, p]);
    }
    function vissza() { p = s.indexOf('`', p + 1) + 1; }
    function dollar(r, q) {
      var a = p, c = s[p + 1];
      if (c === '(' && s[p + 2] === '(') {
        var d = 0; p += 1; var bel = [];
        for (;;) { if (s[p] === '(') { d++; p++; } else if (s[p] === ')') { d--; p++; if (!d) break; } else if (s[p] === '$') dollar(bel, true); else if (p >= n) hiba('$(('); else p++; }
        r.push({ t: 'szam', a: a, b: p, r: bel }); return;
      }
      if (c === '(') { p += 2; var v = var_; var_ = []; var L = lista([')']); if (s[p] !== ')') hiba('$('); p++; var_ = v; r.push({ t: 'par', a: a, b: p, L: L, q: q }); return; }
      if (c === '{') {
        p += 2; var m = /^[#!]?([A-Za-z_][A-Za-z0-9_]*|\d+|[@*#?$!-])(\[[^\]]*\])?/.exec(s.slice(p, p + 200)); if (!m) hiba('${');
        p += m[0].length; var x = { t: 'v', a: a, nev: m[1], elo: /^[#!]/.test(m[0]) && m[0].length > 1 ? m[0][0] : '', ind: m[2] || '', q: q, op: '', r: [] };
        m = /^(:?[-+=?]|##?|%%?|\/\/?|\^\^?|,,?|:|@)/.exec(s.slice(p, p + 3)); if (m) { x.op = m[1]; p += m[1].length; }
        x.aa = p;
        while (p < n && s[p] !== '}') { if (s[p] === '\\') p += 2; else if (s[p] === "'" && !q) egyes(); else if (s[p] === '"') kettes(x.r); else if (s[p] === '$') dollar(x.r, q); else p++; }
        x.ab = p; p++; x.b = p; r.push(x); return;
      }
      if (c === "'" && !q) { p++; var e = p; p++; while (p < n && s[p] !== "'") p += s[p] === '\\' ? 2 : 1; p++; if (s.slice(e, p).indexOf('\n') >= 0) lap.ved.push([e, p]); return; }
      m = /^\$([A-Za-z_][A-Za-z0-9_]*|\d|[@*#?$!-])/.exec(s.slice(p, p + 80));
      if (m) { p += m[0].length; r.push({ t: 'v', a: a, b: p, nev: m[1], op: '', elo: '', ind: '', q: q, r: [] }); return; }
      p++;
    }
    var VEG = /[\s;&|()<>]/;
    function szo() {
      var w = { a: p, r: [] };
      while (p < n) {
        var c = s[p];
        if (c === '\\') { p += 2; continue; }
        if (c === "'") { egyes(); continue; }
        if (c === '"') { kettes(w.r); continue; }
        if (c === '$') { dollar(w.r, false); continue; }
        if (c === '`') { vissza(); continue; }
        if ((c === '<' || c === '>') && s[p + 1] === '(') { var a = p; p += 2; var v = var_; var_ = []; var L = lista([')']); p++; var_ = v; w.r.push({ t: 'foly', a: a, b: p, L: L }); continue; }
        if (c === '(' && /^[A-Za-z_]\w*\+?=$/.test(s.slice(w.a, p))) { p++; w.tomb = []; for (;;) { urestol(); if (s[p] === ')') { p++; break; } if (p >= n) hiba('tömb'); w.tomb.push(szo()); } continue; }
        if (VEG.test(c)) break;
        p++;
      }
      w.b = p; if (w.b === w.a) hiba('üres szó'); return w;
    }
    function atiranyit(k) {
      var m = /^(\d*)(<<<|<<-?|<>|>>|>&|<&|>\||<|>)/.exec(s.slice(p, p + 8)) || /^()(&>>?)/.exec(s.slice(p, p + 3));
      if (!m || (m[2] === '<' || m[2] === '>') && s[p + m[0].length] === '(' && m[0].length === 1) return false;
      var a = p; p += m[0].length; ws(); var w = szo(), x = { op: m[2], a: a, b: p, w: w };
      if (/^<<-?$/.test(m[2])) { var j = s.slice(w.a, w.b); x.h = { jel: j.replace(/['"\\]/g, ''), idez: /['"\\]/.test(j), min: m[2] === '<<-', hol: a }; var_.push(x.h); }
      k.at.push(x); return true;
    }
    function atirok(k) { for (;;) { ws(); if (!atiranyit(k)) break; } k.b = k.at.length ? k.at[k.at.length - 1].b : k.b; }
    function kulcs(x) { return s.substr(p, x.length) === x && (p + x.length >= n || /[\s;&|()<>]/.test(s[p + x.length]) || x === ';;' || x === ')'); }
    function var2(x) { if (!kulcs(x)) hiba('várt: ' + x); p += x.length; }
    function lista(vege) {
      var L = { t: 'lista', e: [], a: p };
      for (;;) {
        urestol(); if (p >= n || vege.some(kulcs)) break;
        var u = esvagy(); L.e.push(u); ws();
        if (s[p] === ';' && s[p + 1] !== ';') p++; else if (s[p] === '&' && s[p + 1] !== '&') { p++; u.hatter = true; }
        u.c = p;
      }
      return L;
    }
    function esvagy() {
      var u = { a: p, r: [{ op: '', oa: p, c: cso() }] };
      for (;;) { u.b = u.r[u.r.length - 1].c.b; ws(); var o = s.substr(p, 2); if (o !== '&&' && o !== '||') { break; } var oa = p; p += 2; urestol(); u.r.push({ op: o, oa: oa, c: cso() }); }
      return u;
    }
    function cso() {
      var c = { a: p, r: [], nem: false }; if (s[p] === '!' && /\s/.test(s[p + 1])) { c.nem = true; p++; ws(); }
      for (;;) { c.r.push(parancs()); c.b = c.r[c.r.length - 1].b; var ment = p; ws(); if (s[p] === '|' && s[p + 1] !== '|') { p += s[p + 1] === '&' ? 2 : 1; urestol(); } else { p = Math.max(ment, p); break; } }
      return c;
    }
    function parancs() {
      var k = { a: p, at: [] }, m;
      if (kulcs('if')) {
        k.t = 'if'; k.ag = []; p += 2;
        var kw = k.a;
        for (;;) {
          var g = { kw: kw }; g.f = lista(['then']); g.th = p; var2('then'); g.ta = p; g.L = lista(['elif', 'else', 'fi']); g.ve = p; k.ag.push(g);
          if (kulcs('elif')) { kw = p; p += 4; continue; }
          if (kulcs('else')) { k.egy = { kw: p }; p += 4; k.egy.ta = p; k.egy.L = lista(['fi']); k.egy.ve = p; }
          k.fi = k.ve = p; var2('fi'); break;
        }
      } else if (kulcs('for')) {
        k.t = 'for'; p += 3; ws(); if (s[p] === '(') hiba('for ((');
        k.v = szo(); ws(); k.w = []; if (kulcs('in')) { k.ina = p; p += 2; for (;;) { ws(); if (s[p] === ';' || s[p] === '\n') break; k.w.push(szo()); } } if (s[p] === ';') p++; urestol(); var2('do'); k.ta = p; k.L = lista(['done']); k.ve = p; var2('done');
      } else if (kulcs('while') || kulcs('until')) {
        k.t = 'while'; p += 5; k.f = lista(['do']); var2('do'); k.ta = p; k.L = lista(['done']); k.ve = p; var2('done');
      } else if (kulcs('case')) {
        k.t = 'case'; p += 4; ws(); k.w = szo(); urestol(); var2('in'); k.ag = [];
        for (;;) {
          urestol(); if (kulcs('esac')) { k.ve = p; p += 4; break; }
          var q = { a: p, m: [] }; if (s[p] === '(') p++;
          for (;;) { ws(); q.m.push(szo()); ws(); if (s[p] === '|') { p++; continue; } if (s[p] === ')') { p++; break; } hiba('case-minta'); }
          q.ta = p; q.L = lista([';;', 'esac']); q.ve = p; if (kulcs(';;')) p += 2; q.b = p; k.ag.push(q);
        }
      } else if (kulcs('{')) { k.t = 'csop'; p++; k.ta = p; k.L = lista(['}']); k.ve = p; var2('}'); }
      else if (s[p] === '(' && s[p + 1] === '(') { k.t = 'nyers'; p = s.indexOf('))', p) + 2; }
      else if (s[p] === '(') { k.t = 'alhej'; p++; k.ta = p; k.L = lista([')']); k.ve = p; p++; }
      else if (kulcs('[[')) {
        k.t = 'dupla'; p += 2; k.r = []; for (;;) { if (/\s/.test(s[p]) && s.substr(p + 1, 2) === ']]') { p += 3; break; } if (s[p] === "'") egyes(); else if (s[p] === '"') kettes(k.r); else if (s[p] === '$') dollar(k.r, false); else if (p >= n) hiba('[['); else p++; }
      } else if ((m = /^([A-Za-z_][\w-]*)[ \t]*\(\)/.exec(s.slice(p, p + 80)))) { p += m[0].length; urestol(); k.t = 'fv'; k.nev = m[1]; k.test = parancs(); k.b = k.test.b; return k; }
      else {
        k.t = 'egy'; k.w = [];
        for (;;) { ws(); if (p >= n || s[p] === '\n' || s[p] === ';' || s[p] === '|' || s[p] === ')' || s[p] === '&' && s[p + 1] !== '>') break; if (atiranyit(k)) continue; if (s[p] === '(') hiba('váratlan ('); k.w.push(szo()); }
        if (!k.w.length && !k.at.length) hiba('üres parancs');
        k.b = Math.max(k.w.length ? k.w[k.w.length - 1].b : 0, k.at.length ? k.at[k.at.length - 1].b : 0); return k;
      }
      k.b = p; atirok(k); return k;
    }
    var L = lista([]); if (p < n) hiba('maradék'); return L;
  }

  // ismert: {VÁLTOZÓ: 'érték'} (kikapcsolt = '')
  function bashEgyszer(s, ismert, ures) {
    var lap = new Lap(s), fa = bashElemez(s, lap);
    function tud(x) { return Object.prototype.hasOwnProperty.call(ismert, x); }
    function txt(a, b) { return s.slice(a, b); }
    // egy szó értéke, ha minden része ismert: {i: szöveg}; ha csak az biztos, hogy nem üres: {n: true}
    function szoErtek(w) {
      var ki = '', biztos = true, nem = false, i = w.a, r = w.r.slice(), q = false;
      while (i < w.b) {
        if (r.length && r[0].a === i) {
          var x = r.shift(); i = x.b;
          if (x.t === 'v' && !x.elo && !x.ind && tud(x.nev) && !x.op) { ki += ismert[x.nev]; if (ismert[x.nev]) nem = true; } else biztos = false;
          continue;
        }
        var c = s[i];
        if (c === '"') { q = !q; i++; continue; }
        if (c === "'" && !q) { var e = s.indexOf("'", i + 1); ki += s.slice(i + 1, e); if (e > i + 1) nem = true; i = e + 1; continue; }
        if (c === '\\') { ki += s[i + 1]; nem = true; i += 2; continue; }
        if (c === '$' || c === '`' || !q && /[*?\[{~]/.test(c)) { biztos = false; i++; continue; }
        ki += c; nem = true; i++;
      }
      return biztos ? { i: ki } : { n: nem };
    }
    function proba(k) { // [ ... ] : 'T' / 'F' / 'U'
      var w = k.w, e, f, o;
      if (k.at.length || txt(w[0].a, w[0].b) !== '[' || txt(w[w.length - 1].a, w[w.length - 1].b) !== ']') return 'U';
      w = w.slice(1, -1);
      if (w.length === 2) {
        o = txt(w[0].a, w[0].b); if (o !== '-n' && o !== '-z') return 'U';
        e = szoErtek(w[1]); if (e.i === undefined && !e.n) return 'U';
        e = e.n || e.i !== ''; return (o === '-n') === !!e ? 'T' : 'F';
      }
      if (w.length === 3) {
        o = txt(w[1].a, w[1].b); e = szoErtek(w[0]); f = szoErtek(w[2]);
        if (e.i === undefined || f.i === undefined) { return 'U'; }
        if (o === '=' || o === '==') return e.i === f.i ? 'T' : 'F'; if (o === '!=') return e.i !== f.i ? 'T' : 'F';
        if (/^-(eq|ne|gt|lt|ge|le)$/.test(o) && /^\d+$/.test(e.i) && /^\d+$/.test(f.i)) { e = +e.i; f = +f.i; return { '-eq': e === f, '-ne': e !== f, '-gt': e > f, '-lt': e < f, '-ge': e >= f, '-le': e <= f }[o] ? 'T' : 'F'; }
      }
      return 'U';
    }
    function tiszta(L) { // csak vizsgálat, nincs mellékhatása
      return L.e.every(function (u) { return u.r.every(function (x) { return x.c.r.every(function (k) { return k.t === 'dupla' || k.t === 'egy' && k.w.length && /^(\[|test|true|false|:)$/.test(txt(k.w[0].a, k.w[0].b)) && !k.w.some(function (w) { return w.r.some(function (y) { return y.t === 'par'; }); }); }); }); });
    }
    function nyers(x) { return x.replace(/^\s+|\s+$/g, ''); }

    /* --- szavak --- */
    function csere(a, b, x) { lap.torol(a, b); if (x) lap.beszur(b, x); }
    function reszek(r) { // igaz, ha minden rész eltűnt
      var mind = true;
      r.forEach(function (x) {
        if (x.t === 'v') {
          if (tud(x.nev) && !x.elo && !x.ind) {
            var u = ismert[x.nev] === '';
            if (/^:?-$/.test(x.op)) {
              if (u) { if (x.q && /["']/.test(txt(x.aa, x.ab))) { mind = false; return; } lap.torol(x.a, x.aa); lap.torol(x.ab, x.b); if (x.r.length) reszek(x.r); mind = false; }
              else { csere(x.a, x.b, /^[A-Za-z0-9_]/.test(s[x.b] || '') ? '${' + x.nev + '}' : '$' + x.nev); mind = false; }
              return;
            }
            if (x.op === ':=' && !u) { csere(x.a, x.b, /^[A-Za-z0-9_]/.test(s[x.b] || '') ? '${' + x.nev + '}' : '$' + x.nev); mind = false; return; }
            if (/^:?\+$/.test(x.op)) {
              if (u) { lap.torol(x.a, x.b); return; }
              if (x.q && /["']/.test(txt(x.aa, x.ab))) { mind = false; return; }
              lap.torol(x.a, x.aa); lap.torol(x.ab, x.b); reszek(x.r); mind = false; return;
            }
            if (u && !/^:?[=?]$/.test(x.op)) { lap.torol(x.a, x.b); return; }
          }
          mind = false; if (x.r.length) reszek(x.r); return;
        }
        if (x.t === 'par') {
          var j = lap.jel(), e = lista(x.L);
          if (e.ures || kikUres(x.L)) { lap.vissza(j); lap.torol(x.a, x.b); return; }
          mind = false; return;
        }
        if (x.t === 'foly') { mind = false; lista(x.L); return; }
        mind = false; if (x.r) reszek(x.r);
      });
      return mind;
    }
    function kikUres(L) { // $(kik "$KIKAPCSOLT"): üres bemenetre semmit nem ad
      if (L.e.length !== 1 || L.e[0].r.length !== 1 || L.e[0].r[0].c.r.length !== 1) return false;
      var k = L.e[0].r[0].c.r[0]; if (k.t !== 'egy' || k.w.length < 2 || ures.indexOf(txt(k.w[0].a, k.w[0].b)) < 0) return false;
      return k.w.slice(1).every(function (w) { return csakKi(w); });
    }
    function csakKi(w) { // a szó csak kikapcsolt változóból áll
      var x = txt(w.a, w.b).replace(/^"|"$/g, ''); return w.r.length === 1 && w.r[0].t === 'v' && tud(w.r[0].nev) && ismert[w.r[0].nev] === '' && !/^:?[-=]$/.test(w.r[0].op) && x === txt(w.r[0].a, w.r[0].b);
    }
    function orzi(k) { // a ciklus törzse csak nem üres elemmel csinál valamit
      var v = txt(k.v.a, k.v.b), m = k.L.e.length && k.L.e.every(function (u) { var x = u.r[0].c.r[0]; return u.r.length > 1 && u.r[1].op === '&&' && x.t === 'egy' && txt(x.a, x.b) === '[ -n "$' + v + '" ]' && u.r.every(function (y) { return y.op !== '||'; }); }); return m;
    }
    function szavak(W, uresek) { // a nyom nélkül eltűnő (idézőjel nélküli) szavak kiesnek
      var maradt = 0;
      W.forEach(function (w) {
        if (w.tomb) { szavak(w.tomb); maradt++; return; }
        if (!w.r.length) { maradt++; return; }
        if (uresek && csakKi(w)) { var q = w.a; while (/[ \t]/.test(s[q - 1])) q--; lap.torol(q, w.b); return; }
        var el = reszek(w.r), x = txt(w.a, w.b), i = w.a, csupa = true;
        w.r.forEach(function (y) { if (y.a !== i) csupa = false; i = y.b; }); if (i !== w.b) csupa = false;
        if (el && csupa) { var a = w.a; while (/[ \t]/.test(s[a - 1])) a--; lap.torol(a, w.b); } else maradt++;
      });
      return maradt;
    }
    function atir(k) { k.at.forEach(function (x) { if (x.h) { if (x.h.r) reszek(x.h.r); } else reszek(x.w.r); }); }

    /* --- parancsok: 'T'/'F' = kiesik, ismert eredménnyel; 'U' = marad --- */
    function torzs(L, hova) { var e = lista(L); if (e.ures) lap.beszur(hova, ' :; '); return e; }
    function kibont(k, ta, L) { // a k összetett parancsból csak az L törzs marad
      if (!L.e.length) { lap.torol(k.a, k.b); return 'T'; }
      var j = lap.jel(), e = lista(L);
      if (e.ures) { lap.vissza(j); lap.torol(k.a, k.b); return 'T'; }
      var elso = L.e[0], utolso = L.e[L.e.length - 1], ak = s.lastIndexOf('\n', k.a - 1) + 1, ae = s.lastIndexOf('\n', elso.a - 1) + 1;
      if (ae > ak) { // többsoros: a keret sorai kiesnek, a törzs kijjebb kerül
        var d = (elso.a - ae) - (/^\s*/.exec(s.slice(ak))[0].length), elotte = s.slice(ak, k.a).trim();
        lap.torol(k.a, ta);
        if (elotte) { lap.torol(ta, elso.a); } // a sor elején más is van (pl. függvényfej): egy sorba kerül
        else lap.beljebb.push([ae, k.ve, Math.max(0, d)]);
        var uv = lap.vege(utolso.a, utolso.c), m = /^([ \t]*#[^\n]*)/.exec(s.slice(uv, k.ve)); // a törzs utolsó sorának megjegyzése maradjon
        lap.torol(uv + (m ? m[1].length : 0), k.b);
      } else { lap.torol(k.a, elso.a); lap.torol(utolso.b, k.b); }
      return 'U';
    }
    function parancs(k) {
      var e, i;
      switch (k.t) {
        case 'egy':
          if (k.w.length) { e = proba(k); if (e !== 'U') { lap.torol(k.a, k.b); return e; } }
          if (k.w.length && txt(k.w[0].a, k.w[0].b) === '[') { k.w.forEach(function (w) { reszek(w.r); }); return 'U'; }
          szavak(k.w); atir(k); return 'U';
        case 'dupla':
          e = /^\[\[ " \$(\w+) " == \*" \$\w+ "\* \]\]$/.exec(txt(k.a, k.b)); if (e && tud(e[1]) && ismert[e[1]] === '') { lap.torol(k.a, k.b); return 'F'; }
          reszek(k.r); return 'U';
        case 'nyers': return 'U';
        case 'fv': i = lap.jel(); if (k.test.t === 'csop') { torzs(k.test.L, k.test.ta); atir(k.test); } else parancs(k.test); return 'U';
        case 'csop': case 'alhej':
          e = lista(k.L); if (e.ures) { if (k.at.length) { lap.beszur(k.ta, ' :; '); atir(k); return 'U'; } lap.torol(k.a, k.b); return 'T'; }
          atir(k); return 'U';
        case 'for':
          if (k.ina !== undefined) { i = lap.jel(); if (!szavak(k.w, orzi(k) ? 1 : 0)) { lap.vissza(i); lap.torol(k.a, k.b); return 'T'; } }
          e = lista(k.L); if (e.ures) { lap.torol(k.a, k.b); return 'T'; } atir(k); return 'U';
        case 'while':
          for (i = 0; i < k.at.length; i++) {
            if (k.at[i].op === '<<<' && csakKi(k.at[i].w)) { lap.torol(k.a, k.b); return 'T'; }
            if (k.at[i].op === '<' && k.at[i].w.r.length === 1 && k.at[i].w.r[0].t === 'foly') {
              var j = lap.jel(), fe = k.at[i].w.r[0].L; e = lista(fe); lap.vissza(j); if (e.ures || nincsKimenet(fe)) { lap.torol(k.a, k.b); return 'T'; }
            }
          }
          lista(k.f); torzs(k.L, k.ta); atir(k); return 'U';
        case 'case': return esetek(k);
        case 'if': return ha(k);
      }
      return 'U';
    }
    function nincsKimenet(L) { // for k in $KI; do echo ...; done | sort : ha a ciklus kiesik, nincs kimenet
      if (L.e.length !== 1 || L.e[0].r.length !== 1) return false;
      var k = L.e[0].r[0].c.r[0]; if (k.t !== 'for' || k.ina === undefined) return false;
      return k.w.every(function (w) { return csakKi(w); });
    }
    function minta(m, x) { // case-minta illik-e; undefined = nem tudni
      var t = txt(m.a, m.b); if (m.r.length) return undefined;
      t = t.replace(/['"]/g, ''); return new RegExp('^' + t.replace(/[.+^${}()|\\]/g, '\\$&').replace(/\*/g, '[^]*').replace(/\?/g, '[^]') + '$').test(x);
    }
    function esetek(k) {
      var e = szoErtek(k.w), i, j;
      if (e.i !== undefined && !k.at.length) {
        for (i = 0; i < k.ag.length; i++) {
          var illik = false; for (j = 0; j < k.ag[i].m.length; j++) { var r = minta(k.ag[i].m[j], e.i); if (r === undefined) { illik = undefined; break; } if (r) { illik = true; break; } }
          if (illik === undefined) break;
          if (illik) return kibont(k, k.ag[i].ta, k.ag[i].L);
        }
        if (i === k.ag.length) { lap.torol(k.a, k.b); return 'T'; }
      }
      reszek(k.w.r); k.ag.forEach(function (g) { lista(g.L); }); atir(k); return 'U';
    }
    function ha(k) {
      var ag = [], veg = null, i, j0 = lap.jel();
      for (i = 0; i < k.ag.length; i++) {
        var j = lap.jel(), e = lista(k.ag[i].f), st = e.st;
        if (st === 'F') { lap.vissza(j); continue; }
        if (st === 'T') { lap.vissza(j); veg = k.ag[i]; break; }
        ag.push(k.ag[i]);
      }
      if (!veg && i === k.ag.length && k.egy) veg = k.egy;
      if (!ag.length) {
        if (!veg) { lap.vissza(j0); lap.torol(k.a, k.b); return 'T'; }
        if (k.at.length) { lap.vissza(j0); return 'U'; }
        return kibont(k, veg.ta, veg.L);
      }
      // marad feltételes ág
      var mindUres = true, kiment = [];
      ag.concat(veg ? [veg] : []).forEach(function (g) { var x = lista(g.L); g.ures = x.ures; if (!x.ures) mindUres = false; });
      if (mindUres && ag.every(function (g) { return tiszta(g.f); })) { lap.vissza(j0); lap.torol(k.a, k.b); return 'T'; }
      ag.forEach(function (g) { if (g.ures) lap.beszur(g.ta, ' :; '); });
      if (veg && veg.ures) { veg = null; }
      var mind = k.ag.concat(k.egy ? [k.egy] : []);
      mind.forEach(function (g, x) {
        var kov = x + 1 < mind.length ? mind[x + 1].kw : k.fi;
        if (g !== veg && ag.indexOf(g) < 0) lap.torol(g.kw, kov);
      });
      if (ag[0] !== k.ag[0]) { lap.torol(ag[0].kw, ag[0].kw + 2); }
      if (veg && veg.f) { lap.torol(veg.kw, veg.ta); lap.beszur(veg.ta, 'else'); }
      atir(k); return 'U';
    }
    function cso(c) {
      var i, e;
      if (c.r.length === 1) { e = parancs(c.r[0]); if (c.nem && e !== 'U') { lap.torol(c.a, c.b); return e === 'T' ? 'F' : 'T'; } return e; }
      var k = c.r[0]; // echo "$KI" | while read ... : egy üres sort kapna, azzal nem csinál semmit
      if (k.t === 'egy' && k.w.length === 2 && !k.at.length && txt(k.w[0].a, k.w[0].b) === 'echo' && csakKi(k.w[1]) && c.r.some(function (x) { return x.t === 'while'; })) { lap.torol(c.a, c.b); return 'T'; }
      if (k.t === 'for' && k.ina !== undefined && k.w.length && k.w.every(csakKi) && c.r.slice(1).every(function (x) { return x.t === 'egy' && /^(sort|uniq|grep|xargs|tr)$/.test(txt(x.w[0].a, x.w[0].b)); })) { lap.torol(c.a, c.b); return 'T'; }
      c.r.forEach(function (x) { var j = lap.jel(); if (parancs(x) !== 'U') lap.vissza(j); });
      return 'U';
    }
    function esvagy(u) {
      var st = 'U', marad = [], i, x, e, j0 = lap.jel(), j, kesobbVagy;
      for (i = 0; i < u.r.length; i++) {
        x = u.r[i];
        if (i && (st === 'T' && x.op === '||' || st === 'F' && x.op === '&&')) continue; // nem fut le
        var feltetlen = !i || st !== 'U'; j = lap.jel(); e = cso(x.c);
        if (feltetlen) { if (e === 'U') { marad = [x]; st = 'U'; } else { lap.vissza(j); st = e; } continue; }
        if (e === 'U') { marad.push(x); continue; }
        lap.vissza(j);
        if (e === 'T' && x.op === '&&' || e === 'F' && x.op === '||') continue;
        kesobbVagy = u.r.slice(i + 1).some(function (y) { return y.op === (e === 'F' ? '||' : '&&'); });
        if (kesobbVagy) { lap.vissza(j0); return 'U'; }
        if (e === 'F' && marad.every(function (y) { return tiszta({ e: [{ r: [y] }] }); })) { lap.vissza(j0); lap.torol(u.a, u.b); return 'F'; }
        break; // X && hamis: az X marad, a többi kiesik
      }
      if (!marad.length) { lap.vissza(j0); lap.torol(u.a, u.b); return st; }
      var elso = marad[0], v = marad[marad.length - 1];
      if (marad.length !== u.r.length) {
        lap.torol(u.a, elso.c.a);
        for (i = 1; i < marad.length; i++) { var pe = marad[i - 1].c.b; if (u.r.indexOf(marad[i]) !== u.r.indexOf(marad[i - 1]) + 1) lap.torol(/\s/.test(s[pe]) ? pe + 1 : pe, marad[i].oa); }
        lap.torol(v.c.b, u.b);
        if (marad.length === 1 && elso.c.r.length === 1 && elso.c.r[0].t === 'csop' && !elso.c.r[0].at.length && !elso.c.nem) { // { ...; } keret nélkül
          var k = elso.c.r[0], L = k.L, uj = { a: u.a, b: k.b, ve: k.ve }; lap.vissza(j0); lap.torol(u.a, k.a); lap.torol(k.b, u.b); return kibont(uj, k.ta, L);
        }
      }
      return 'U';
    }
    function lista(L) {
      var maradt = 0, st = 'T', elozo = null;
      L.e.forEach(function (u, i) {
        var j = lap.jel(), e = esvagy(u);
        if (e === 'U' || u.hatter) { if (u.hatter && e !== 'U') lap.vissza(j); maradt++; st = 'U'; elozo = u; return; }
        lap.vissza(j); if (!maradt) st = e;
        var kov = L.e[i + 1], a = u.a, b = u.c;
        if (kov && s.slice(u.c, kov.a).indexOf('\n') < 0) b = kov.a; // ugyanabban a sorban folytatódik
        else { b = lap.vege(u.a, b); if (elozo && s.slice(elozo.c, u.a).indexOf('\n') < 0) a = elozo.c; }
        lap.torol(a, b);
      });
      return { ures: !maradt, st: L.e.length === 1 || !maradt ? st : 'U' };
    }
    lista(fa);
    return lap.kiir();
  }

  function valtozik(s, v) { // a szkript maga is ad-e értéket ennek a változónak
    return new RegExp('(^|[\\s;(&|{])(local |export |declare )?' + v + '\\+?=|\\$\\{' + v + ':?=|\\bread\\b[^;|\\n]*\\s' + v + '\\b|\\bfor ' + v + '\\b', 'm').test(s);
  }
  function bash(torzs, ertekek) {
    var t = torzs, e, k = 0;
    do {
      e = t; var ism = {}; Object.keys(ertekek).forEach(function (v) { var c = t.replace(/^\s*#.*$/mg, ''); if (ertekek[v] !== '') c = c.split('${' + v + ':=').join('${' + v + ':-'); if (!valtozik(c, v)) ism[v] = ertekek[v]; });
      t = bashEgyszer(t, ism, ['kik']);
    } while (t !== e && ++k < 6);
    return t;
  }

  /* ================= PowerShell ================= */
  function psElemez(s, lap) {
    var p = 0, n = s.length;
    function hiba(m) { throw new Error('ps-elemzés: ' + m + ' @' + s.slice(0, p).split('\n').length + ': ' + s.slice(p, p + 60).split('\n')[0]); }
    function ws(uj) {
      for (;;) {
        var c = s[p];
        if (c === ' ' || c === '\t' || uj && c === '\n') p++;
        else if (c === '`' && s[p + 1] === '\n') p += 2;
        else if (c === '#' && (p === 0 || /[\s;(){}]/.test(s[p - 1]))) { var a = p; while (p < n && s[p] !== '\n') p++; lap.megj.push([a, p]); }
        else return;
      }
    }
    function szoveg(r) {
      var a = p, c;
      if (s[p] === '@' && (s[p + 1] === "'" || s[p + 1] === '"')) { c = s[p + 1]; var e = s.indexOf('\n' + c + '@', p); if (e < 0) hiba('here-string'); p = e + 3; lap.ved.push([a, p]); return; }
      c = s[p]; p++;
      for (;;) {
        if (p >= n) { p = a; hiba('nyitott idézőjel'); }
        if (s[p] === c) { if (s[p + 1] === c) { p += 2; continue; } p++; break; }
        if (c === '"' && s[p] === '`') { p += 2; continue; }
        if (c === '"' && s[p] === '$' && s[p + 1] === '(') { p += 2; r.push({ t: 'L', L: lista(')') }); if (s[p] !== ')') hiba('$('); p++; continue; }
        p++;
      }
      if (s.slice(a, p).indexOf('\n') >= 0) lap.ved.push([a, p]);
    }
    function szo() { var m = /^[A-Za-z][\w-]*/.exec(s.slice(p, p + 60)); return m ? m[0].toLowerCase() : ''; }
    function lista(veg) { // utasítások a záró jelig (azt nem lépi át)
      var L = { a: p, e: [] };
      for (;;) { ws(true); while (s[p] === ';') { p++; ws(true); } if (p >= n || s[p] === veg) break; if (s[p] === '}' || s[p] === ')') hiba('váratlan ' + s[p]); var u = utasitas(veg); L.e.push(u); ws(); if (s[p] === ';') p++; u.c = p; }
      return L;
    }
    function blokk() { ws(true); if (s[p] !== '{') hiba('várt: {'); var k = { a: p }; p++; k.ta = p; k.L = lista('}'); if (s[p] !== '}') hiba('nyitott {'); k.ve = p; p++; k.b = p; return k; }
    function zarojel(r) { var a = p; p++; var L = lista(')'); if (s[p] !== ')') hiba('nyitott ('); p++; r.push({ t: 'L', L: L }); return [a, p]; }
    function ha() {
      var k = { t: 'if', a: p, ag: [], egy: null }, kw = p; p += 2;
      for (;;) {
        ws(true); var g = { kw: kw, r: [] }; if (s[p] !== '(') hiba('if ('); var z = zarojel(g.r); g.fa = z[0] + 1; g.fb = z[1] - 1; g.bl = blokk(); k.ag.push(g); k.b = p;
        var ment = p; ws(true); var w = szo();
        if (w === 'elseif') { kw = p; p += 6; continue; }
        if (w === 'else') { k.egy = { kw: p }; p += 4; k.egy.bl = blokk(); k.b = p; } else p = ment;
        return k;
      }
    }
    function utasitas(veg) {
      var u = { a: p, r: [] }, w = szo(), elso = true, utols = p;
      if (w === 'foreach' && /^foreach\s*\(/i.test(s.slice(p, p + 20))) {
        u.t = 'foreach'; p += 7; ws(); p++; var m = /^\s*\$\w+\s+in\s+/i.exec(s.slice(p, p + 80)); if (!m) hiba('foreach'); p += m[0].length; u.fa = p; var d = 0;
        var bel = { r: [] }; for (;;) { ws(true); if (s[p] === ')') break; if (p >= n) hiba('foreach ('); elem(bel.r); }
        u.fb = p; u.r = bel.r; p++; u.bl = blokk(); u.b = p; return u;
      }
      for (;;) {
        var elott = p; ws(); if (p >= n || s[p] === ';' || s[p] === veg || s[p] === ')' || s[p] === '}') { break; }
        if (s[p] === '\n') { if (/(\||,|\+|=|-and|-or|\()\s*$/.test(s.slice(Math.max(0, utols - 5), utols))) { ws(true); continue; } break; }
        if (szo() === 'if' && /^if\s*\(/i.test(s.slice(p, p + 12)) && /[\s;({=]/.test(s[p - 1] || '\n')) { var h = ha(); u.r.push(h); if (h.a === u.a) { u.t = 'if'; u.if_ = h; utols = p; u.b = p; return u; } utols = p; continue; }
        elem(u.r); utols = p;
        if (s[p - 1] === '}') { var ment = p; ws(true); w = szo(); if (w === 'catch' || w === 'finally' || w === 'while' && /^do\b/.test(s.slice(u.a, u.a + 3))) continue; p = ment; }
      }
      u.b = utols; if (u.b === u.a) hiba('üres utasítás'); return u;
    }
    function elem(r) {
      var c = s[p];
      if (c === "'" || c === '"' || c === '@' && (s[p + 1] === "'" || s[p + 1] === '"')) { szoveg(r); return; }
      if (c === '(') { zarojel(r); return; }
      if (c === '{') { var b = blokk(); r.push({ t: 'L', L: b.L }); return; }
      if ((c === '$' || c === '@') && s[p + 1] === '{' && c === '@') { p++; b = blokk(); r.push({ t: 'L', L: b.L }); return; }
      if (c === '$' && s[p + 1] === '{') { p = s.indexOf('}', p) + 1; return; }
      if (c === '`') { p += 2; return; }
      if (/[A-Za-z0-9_$]/.test(c)) { while (p < n && /[\w$:.-]/.test(s[p])) p++; return; }
      p++;
    }
    var L = lista(''); if (p < n) hiba('maradék'); return L;
  }

  function psEgyszer(s, ismert, ures) {
    var lap = new Lap(s), fa = psElemez(s, lap);
    function tud(x) { return Object.prototype.hasOwnProperty.call(ismert, x); }
    // feltétel: 'T' / 'F' / 'U'; a biztosan ismert tagokat kiveszi
    function felt(a, b) {
      while (/\s/.test(s[a])) a++; while (b > a && /\s/.test(s[b - 1])) b--;
      var d = 0, i = a, reszek = [], op = null, ut = a, x = s;
      function idez(k) { var c = x[k], e = k + 1; while (e < b && x[e] !== c) e += c === '"' && x[e] === '`' ? 2 : 1; return e + 1; }
      while (i < b) {
        if (x[i] === "'" || x[i] === '"') { i = idez(i); continue; }
        if (x[i] === '(' || x[i] === '{') { d++; i++; continue; } if (x[i] === ')' || x[i] === '}') { d--; i++; continue; }
        var m = !d && /^-(and|or)\b/i.exec(x.slice(i, i + 5));
        if (m) { if (op && op !== m[1].toLowerCase()) return 'U'; op = m[1].toLowerCase(); reszek.push([ut, i]); i += m[0].length; ut = i; continue; }
        i++;
      }
      reszek.push([ut, b]);
      if (reszek.length > 1) {
        var kuka = op === 'and' ? 'T' : 'F', dont = op === 'and' ? 'F' : 'T', j = lap.jel(), marad = [], e;
        for (i = 0; i < reszek.length; i++) { e = felt(reszek[i][0], reszek[i][1]); if (e === dont) { lap.vissza(j); return dont; } if (e === 'U') marad.push(reszek[i]); }
        if (!marad.length) { lap.vissza(j); return kuka; }
        if (marad.length < reszek.length) {
          var elozo = null;
          reszek.forEach(function (r, i) {
            if (marad.indexOf(r) >= 0) { if (!elozo) { var q = r[0]; while (/\s/.test(s[q])) q++; lap.torol(a, q); } elozo = r; return; }
            if (elozo) { var v = elozo[1]; while (/\s/.test(s[v - 1])) v--; lap.torol(v, i + 1 < reszek.length ? r[1] : b); }
          });
        }
        return 'U';
      }
      var t = s.slice(a, b), m2;
      if ((m2 = /^(-not\s+|!\s*)/i.exec(t))) { e = felt(a + m2[0].length, b); return e === 'T' ? 'F' : e === 'F' ? 'T' : 'U'; }
      if (t[0] === '(' && t[t.length - 1] === ')') { d = 0; for (i = 0; i < t.length; i++) { if (t[i] === '(') d++; else if (t[i] === ')') { d--; if (!d) break; } } if (i === t.length - 1) return felt(a + 1, b - 1); }
      if ((m2 = /^\$(\w+)$/.exec(t)) && tud(m2[1])) return ismert[m2[1]] === '' ? 'F' : 'T';
      if ((m2 = /^\$(\w+)\s+-(eq|ne)\s+'([^']*)'$/i.exec(t)) && tud(m2[1]) && ismert[m2[1]] !== '') { e = ismert[m2[1]].toLowerCase() === m2[3].toLowerCase(); return (m2[2].toLowerCase() === 'eq') === e ? 'T' : 'F'; }
      return 'U';
    }
    function kibont(k, bl) {
      var L = bl.L; if (!L.e.length) { lap.torol(k.a, k.b); return 'T'; }
      var j = lap.jel(), e = lista(L); if (e) { lap.vissza(j); lap.torol(k.a, k.b); return 'T'; }
      var elso = L.e[0], utolso = L.e[L.e.length - 1], ak = s.lastIndexOf('\n', k.a - 1) + 1, ae = s.lastIndexOf('\n', elso.a - 1) + 1;
      if (ae > ak && !s.slice(ak, k.a).trim()) {
        lap.torol(k.a, bl.ta); lap.beljebb.push([ae, bl.ve, Math.max(0, (elso.a - ae) - (k.a - ak))]);
        var m = /^([ \t]*#[^\n]*)/.exec(s.slice(utolso.c, bl.ve)); lap.torol(utolso.c + (m ? m[1].length : 0), k.b);
      } else { lap.torol(k.a, elso.a); lap.torol(utolso.b, k.b); }
      return 'U';
    }
    function ha(k, kifejezes) {
      var ag = [], veg = null, i, j0 = lap.jel();
      for (i = 0; i < k.ag.length; i++) {
        var g = k.ag[i], j = lap.jel(), e = felt(g.fa, g.fb);
        if (e === 'F') { lap.vissza(j); continue; } if (e === 'T') { lap.vissza(j); veg = g; break; }
        reszek(g.r); ag.push(g);
      }
      if (!veg && i === k.ag.length && k.egy) veg = k.egy;
      if (!ag.length) {
        if (!veg) { if (kifejezes) { lap.vissza(j0); return 'U'; } lap.vissza(j0); lap.torol(k.a, k.b); return 'T'; }
        if (kifejezes && (veg.bl.L.e.length !== 1)) { lap.vissza(j0); return 'U'; }
        return kibont(k, veg.bl);
      }
      ag.concat(veg ? [veg] : []).forEach(function (g) { lista(g.bl.L); });
      var mind = k.ag.concat(k.egy ? [k.egy] : []);
      mind.forEach(function (g, x) { if (g !== veg && ag.indexOf(g) < 0) lap.torol(x ? mind[x - 1].bl.b : g.kw, x ? g.bl.b : mind[x + 1].kw); });
      if (ag[0] !== k.ag[0]) lap.torol(ag[0].kw, ag[0].kw + 4);
      if (veg && veg.fa) { lap.torol(veg.kw, veg.bl.a); lap.beszur(veg.bl.a, 'else '); }
      return 'U';
    }
    function reszek(r) { r.forEach(function (x) { if (x.t === 'if') ha(x, true); else if (x.t === 'L') lista(x.L); }); }
    function utasitas(u) {
      if (u.t === 'if') return ha(u.if_, false);
      if (u.t === 'foreach') {
        var t = s.slice(u.fa, u.fb).trim(), m = /^(?:([a-z]+) )?\$(\w+)$/.exec(t);
        if (m && tud(m[2]) && ismert[m[2]] === '' && (!m[1] || ures.indexOf(m[1]) >= 0)) { lap.torol(u.a, u.b); return 'T'; }
        reszek(u.r); if (lista(u.bl.L)) { lap.torol(u.a, u.b); return 'T'; } return 'U';
      }
      reszek(u.r); return 'U';
    }
    function lista(L) { // igaz, ha semmi nem maradt belőle
      var maradt = 0, elozo = null;
      L.e.forEach(function (u, i) {
        var j = lap.jel(), e = utasitas(u); if (e === 'U') { maradt++; elozo = u; return; }
        lap.vissza(j); var kov = L.e[i + 1], a = u.a, b = u.c;
        if (kov && s.slice(u.c, kov.a).indexOf('\n') < 0) b = kov.a; else if (elozo && s.slice(elozo.c, u.a).indexOf('\n') < 0) a = elozo.c;
        lap.torol(a, b);
      });
      return L.e.length > 0 && !maradt;
    }
    lista(fa);
    return lap.kiir();
  }
  function ps(torzs, ertekek) {
    var t = torzs, e, k = 0;
    do {
      e = t; var ism = {}, c = t.replace(/^\s*#.*$/mg, '');
      Object.keys(ertekek).forEach(function (v) { var d = ertekek[v] === '' ? c : c.replace(new RegExp('if \\(-not \\$' + v + '\\) \\{ \\$' + v + ' = [^{}]*\\}', 'g'), ''); if (!new RegExp('\\$(script:|global:)?' + v + '\\s*(\\+|-)?=[^=]|,\\s*\\$' + v + '\\s*=|foreach\\s*\\(\\s*\\$' + v + '\\s', 'i').test(d)) ism[v] = ertekek[v]; });
      t = psEgyszer(t, ism, ['sorok', 'szavak', 'kik']);
    } while (t !== e && ++k < 6);
    return t;
  }

  /* a sor végén feleslegessé vált pontosvessző, a [VÁLTOZÓ] címkék a megjegyzések elejéről */
  function cimke(t, ert) {
    var ki = [], dob = false;
    t.split('\n').forEach(function (l) {
      var m = /^([ \t]*# )\[([A-Z0-9_ -]+)\] ?(.*)$/.exec(l);
      if (m) { dob = m[2].trim().split(/\s+/).every(function (v) { return ert[v] === ''; }); if (!dob && m[3].trim()) ki.push(m[1] + m[3]); return; }
      if (dob && /^\s*#/.test(l)) return;
      dob = false; ki.push(l);
    });
    return ki.join('\n');
  }

  /* A teljes szkriptből (fejléc + változók + parancsok) a leszűkített változat. A kikapcsolt változó sora: #NEV='...' vagy #$NEV='...' */
  function szukit(teljes, nyelv) {
    var i = teljes.search(/^# =+ VÁLTOZÓK/m), j = teljes.search(/^# =+ PARANCSOK/m); if (i < 0 || j < 0) return teljes;
    var fej = teljes.slice(0, i), valt = teljes.slice(i, j).split('\n').slice(1), torzs = teljes.slice(j).split('\n').slice(1).join('\n'), ert = {}, ki = [], nyit = null;
    function db(x) { return (x.match(/'/g) || []).length; }
    valt.forEach(function (l) {
      if (nyit) { if (db(l) % 2) { var z = l.indexOf("'"); nyit.e += '\n' + l.slice(0, z); ert[nyit.v] = nyit.ki ? '' : nyit.e; if (!nyit.ki) ki.push(l); nyit = null; } else { nyit.e += '\n' + l; if (!nyit.ki) ki.push(l); } return; }
      var m = /^(#?)\$?([A-Z][A-Z0-9_]*)=(.*)$/.exec(l);
      if (!m) { if (l.trim()) ki.push(l); return; }
      var a = m[3].indexOf("'"), be = !m[1];
      if (a === 0 && db(m[3]) % 2) { nyit = { v: m[2], ki: !be, e: m[3].slice(1) }; if (be) ki.push(l); return; }
      var v = a === 0 ? m[3].slice(1, m[3].indexOf("'", 1)) : /^\S*/.exec(m[3])[0];
      ert[m[2]] = be ? v : ''; if (be && v !== '') ki.push(l.replace(/(\s{2,}# )ha /, '$1'));
    });
    ki = ki.map(function (l) { var m = /^(.*?\S)\s{2,}(# .*)$/.exec(l); return m && !(db(m[1]) % 2) ? m[1] + new Array(Math.max(2, 39 - m[1].length)).join(' ') + m[2] : l; }); // a magyarázatok egy oszlopba
    var t = (nyelv === 'ps' ? ps : bash)(torzs, ert);
    return fej + '# ===== VÁLTOZÓK =====\n' + ki.join('\n') + '\n# ===== PARANCSOK =====\n' + cimke(t, ert);
  }
  G.szukit = szukit;
  if (typeof module !== 'undefined' && module.exports) module.exports = { szukit: szukit, bash: bash, ps: ps, bashElemez: bashElemez, psElemez: psElemez, Lap: Lap };
})(typeof window !== 'undefined' ? window : globalThis);
