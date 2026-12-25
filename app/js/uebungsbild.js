/* Bewegungsbilder zu den Übungen (eigene Zeichnung). Ohne Abhängigkeiten.
   Uebungsbild.zeichne(ctx, daten, id, bild, breite, dunkel)    ein Standbild; bild = Kommazahl zwischen 0 und Zahl der Bilder
   Uebungsbild.starte(canvas, daten, id, {dunkel})              spielt die Bewegung ab, liefert {stopp(), umschalten()} */
(function (root) {
  function kapsel(c, x1, y1, r1, x2, y2, r2) {
    c.beginPath(); c.arc(x1, y1, r1, 0, 7); c.fill(); c.beginPath(); c.arc(x2, y2, r2, 0, 7); c.fill();
    var dx = x2 - x1, dy = y2 - y1, d = Math.hypot(dx, dy); if (d <= Math.abs(r1 - r2) + .01) return;
    var ux = dx / d, uy = dy / d, s = (r1 - r2) / d, k = Math.sqrt(1 - s * s);
    var ax = ux * s - uy * k, ay = uy * s + ux * k, bx = ux * s + uy * k, by = uy * s - ux * k;
    c.beginPath(); c.moveTo(x1 + ax * r1, y1 + ay * r1); c.lineTo(x2 + ax * r2, y2 + ay * r2); c.lineTo(x2 + bx * r2, y2 + by * r2); c.lineTo(x1 + bx * r1, y1 + by * r1); c.closePath(); c.fill();
  }
  function zeichne(c, D, id, bild, breite, dunkel) {
    var e = D.uebungen[id]; if (!e) return false;
    var z = breite / D.w, n = e.frames.length, F = function (k) { return D.farben[k][dunkel ? 1 : 0]; };
    var a = Math.floor(bild), t = bild - a, A = e.frames[a % n], B = e.frames[e.mode === "kreis" ? (a + 1) % n : Math.min(a + 1, n - 1)];
    c.save(); c.scale(z, z); c.beginPath(); c.rect(0, 0, D.w, D.h); c.clip();
    c.fillStyle = F("grund"); c.fillRect(0, 0, D.w, D.h); c.fillStyle = F("boden"); c.fillRect(0, D.boden, D.w, D.h - D.boden);
    c.lineCap = c.lineJoin = "round";
    e.shapes.forEach(function (s) {
      var v = s.p; if (!v) { v = []; for (var i = s.i; i < s.i + s.n; i++) v.push(A[i] + (B[i] - A[i]) * t); }
      c.fillStyle = c.strokeStyle = F(s.c); c.lineWidth = s.w || 1;
      if (s.k === "T") return kapsel(c, v[0], v[1], v[2], v[3], v[4], v[5]);
      c.beginPath();
      if (s.k === "C" || s.k === "O") c.arc(v[0], v[1], v[2], 0, 7); else for (var j = 0; j < v.length; j += 2) j ? c.lineTo(v[j], v[j + 1]) : c.moveTo(v[j], v[j + 1]);
      if (s.k === "L" || s.k === "O") c.stroke(); else c.fill();
    });
    c.restore(); return true;
  }
  /* Zeit in Sekunden -> Bildnummer */
  function bildZu(e, sek) {
    var p = (sek / e.dur) % 1, n = e.frames.length;
    return e.mode === "kreis" ? p * n : (1 - Math.cos(p * 2 * Math.PI)) / 2 * (n - 1);
  }
  function starte(cv, D, id, o) {
    o = o || {}; var e = D.uebungen[id]; if (!e) return null;
    var ruhig = root.matchMedia && matchMedia("(prefers-reduced-motion: reduce)").matches, laeuft = !ruhig, raf = 0, t0 = 0, weg = 0;
    function mal(b) {
      var w = Math.round(cv.clientWidth * (root.devicePixelRatio || 1)), h = Math.round(w * D.h / D.w); if (!w) return;
      if (cv.width !== w || cv.height !== h) { cv.width = w; cv.height = h; } zeichne(cv.getContext("2d"), D, id, b, w, !!o.dunkel);
    }
    function lauf(t) { if (!t0) t0 = t; weg = (t - t0) / 1000; mal(bildZu(e, weg)); raf = laeuft ? requestAnimationFrame(lauf) : 0; }
    if (laeuft) raf = requestAnimationFrame(lauf); else mal(e.b);
    return { stopp: function () { laeuft = false; cancelAnimationFrame(raf); }, umschalten: function () { laeuft = !laeuft; if (laeuft) { t0 = 0; raf = requestAnimationFrame(lauf); } else { cancelAnimationFrame(raf); mal(e.b); } } };
  }
  root.Uebungsbild = { zeichne: zeichne, bildZu: bildZu, starte: starte };
})(typeof window !== "undefined" ? window : globalThis);
