// Plays back web/recording.json, the saved output of a real run of the Swift code (tools/record.py).
// Nothing here detects anything: every number on the page comes from that file.
"use strict";

const COLORS = { up: "#58a6ff", north: "#3fb950", east: "#d2a8ff", ratio: "#f0b429", p: "#ff7b72", s: "#79c0ff" };
const ui = id => document.getElementById(id);
let rec = null, sc = null, t = 0, playing = false, last = 0;

function fmt(x, d) { return Number(x).toFixed(d); }

function setState() {
  const shown = visibleFindings();
  ui("state").value = JSON.stringify({
    ready: true, scenario: ui("scenario").selectedIndex, time: +t.toFixed(2), recordedAt: rec.recordedAt,
    triggered: shown.triggered, magnitude: shown.magnitude ?? null, distanceKm: shown.distanceKm ?? null,
  });
}

// What a live run would have shown by time t: the trigger and P as soon as the trigger fires, S, distance and
// magnitude once the event has ended (the analysis needs the whole event).
function visibleFindings() {
  const fs = sc.sampleRate, ev = sc.events[0];
  const out = { triggered: false };
  if (!ev || t * fs < ev[0]) return out;
  out.triggered = true;
  out.trigger = ev[0] / fs;
  if (sc.pIndex !== undefined) out.p = sc.pIndex / fs;
  if (t * fs >= ev[1]) {
    out.ended = ev[1] / fs;
    if (sc.sIndex !== undefined) out.s = sc.sIndex / fs;
    if (sc.distanceKm !== undefined) out.distanceKm = sc.distanceKm;
    if (sc.magnitude !== undefined) out.magnitude = sc.magnitude;
  }
  return out;
}

function draw() {
  const c = ui("traces"), g = c.getContext("2d");
  const W = c.width, H = c.height, left = 92, right = 12, n = sc.count, fs = sc.sampleRate;
  const dur = n / fs, x = s => left + (s / dur) * (W - left - right);
  g.clearRect(0, 0, W, H);
  const rows = [
    ["up", "Up (vertical)"], ["north", "North"], ["east", "East"], ["ratio", "STA/LTA"],
  ];
  const rowH = (H - 30) / rows.length;
  const now = Math.min(n, Math.floor(t * fs));
  const unit = sc.truth ? "m/s\u00b2" : "counts";
  let scale = 0;
  for (const k of ["up", "north", "east"]) for (const v of sc[k]) scale = Math.max(scale, Math.abs(v));
  rows.forEach(([key, label], r) => {
    const top = 6 + r * rowH, mid = top + rowH / 2;
    g.strokeStyle = "#2d333b"; g.lineWidth = 1;
    g.beginPath(); g.moveTo(left, top + rowH - 2); g.lineTo(W - right, top + rowH - 2); g.stroke();
    g.fillStyle = "#9aa5b1"; g.font = "13px system-ui, sans-serif";
    g.fillText(label, 6, mid + 4);
    const data = sc[key];
    let yOf;
    if (key === "ratio") {
      const top2 = Math.max(sc.triggerOn * 1.6, ...data);
      yOf = v => top + rowH - 4 - (v / top2) * (rowH - 10);
      for (const [lvl, txt] of [[sc.triggerOn, "on"], [sc.triggerOff, "off"]]) {
        g.strokeStyle = "#6e5a1f"; g.setLineDash([5, 4]);
        g.beginPath(); g.moveTo(left, yOf(lvl)); g.lineTo(W - right, yOf(lvl)); g.stroke(); g.setLineDash([]);
        g.fillStyle = "#9a7b2a"; g.fillText(txt + " " + lvl, W - right - 48, yOf(lvl) - 3);
      }
    } else {
      yOf = v => mid - (v / scale) * (rowH / 2 - 4);
      if (r === 0) { g.fillStyle = "#6b7480"; g.fillText("\u00b1" + scale.toPrecision(2) + " " + unit, 6, top + 14); }
    }
    g.strokeStyle = COLORS[key]; g.lineWidth = 1.2; g.beginPath();
    const step = Math.max(1, Math.floor(n / (W - left - right) / 2));
    for (let i = 0; i < now; i += step) {
      let lo = data[i], hi = data[i];
      for (let j = i; j < Math.min(now, i + step); j++) { lo = Math.min(lo, data[j]); hi = Math.max(hi, data[j]); }
      const px = x(i / fs);
      if (i === 0) g.moveTo(px, yOf(lo)); else g.lineTo(px, yOf(lo));
      g.lineTo(px, yOf(hi));
    }
    g.stroke();
  });
  // Arrival marks, once a live run would have shown them.
  const f = visibleFindings();
  for (const [key, time, txt] of [["p", f.p, "P"], ["s", f.s, "S"]]) {
    if (time === undefined) continue;
    g.strokeStyle = COLORS[key]; g.lineWidth = 2;
    g.beginPath(); g.moveTo(x(time), 4); g.lineTo(x(time), H - 26); g.stroke();
    g.fillStyle = COLORS[key]; g.font = "bold 14px system-ui, sans-serif"; g.fillText(txt, x(time) + 4, 18);
  }
  // Time axis and cursor.
  g.fillStyle = "#9aa5b1"; g.font = "12px system-ui, sans-serif";
  for (let s = 0; s <= dur; s += dur > 40 ? 10 : 5) g.fillText(s + " s", x(s) - 8, H - 8);
  g.strokeStyle = "#e6edf3"; g.lineWidth = 1;
  g.beginPath(); g.moveTo(x(t), 4); g.lineTo(x(t), H - 26); g.stroke();
}

function table() {
  const f = visibleFindings(), tr = sc.truth;
  const wait = "<td class=wait>waiting</td>";
  const rows = [
    ["Trigger", f.triggered ? `<td>${fmt(f.trigger, 2)} s</td>` : wait, ""],
    ["P arrival", f.p !== undefined ? `<td>${fmt(f.p, 2)} s</td>` : wait, tr ? fmt(tr.pArrivalSeconds, 2) + " s" : ""],
  ];
  if (sc.magnitude !== undefined || tr) {
    rows.push(
      ["S arrival", f.s !== undefined ? `<td>${fmt(f.s, 2)} s</td>` : wait, tr ? fmt(tr.sArrivalSeconds, 2) + " s" : ""],
      ["Distance", f.distanceKm !== undefined ? `<td>${fmt(f.distanceKm, 1)} km</td>` : wait, tr ? fmt(tr.distanceKm, 1) + " km" : ""],
      ["Magnitude (ML)", f.magnitude !== undefined ? `<td>${fmt(f.magnitude, 2)}</td>` : wait, tr ? fmt(tr.magnitude, 2) : ""],
    );
  }
  ui("truthHead").textContent = tr ? "True value" : "";
  ui("found").innerHTML = rows.map(([a, b, c]) => `<tr><th>${a}</th>${b}<td>${c}</td></tr>`).join("");
}

function frame(ms) {
  const dur = sc.count / sc.sampleRate;
  if (playing) {
    t = Math.min(dur, t + (ms - last) / 1000 * +ui("speed").value);
    if (t >= dur) { playing = false; ui("play").textContent = "Play"; }
  }
  last = ms;
  ui("scrub").value = Math.round(t / dur * 1000);
  ui("clock").textContent = fmt(t, 1) + " s";
  draw(); table(); setState();
  requestAnimationFrame(frame);
}

function choose(i) {
  sc = rec.scenarios[i];
  t = 0;
  ui("note").textContent = sc.note;
}

async function main() {
  rec = await (await fetch("recording.json")).json();
  const day = rec.recordedAt.slice(0, 10);
  ui("recorded").textContent = `Recording of a real run: the Swift code (SeismoKit) ran on ${rec.platform} with ` +
    `${rec.swift} on ${day} (${rec.recordedAt.slice(11, 16)} UTC). This page plays back the output of that run; it ` +
    `does not run Swift in your browser.`;
  rec.scenarios.forEach((s, i) => ui("scenario").add(new Option(s.name, i)));
  const m = rec.measure;
  ui("numbers").innerHTML = `<h2>Measured in the same run</h2><p>${m.quakes} simulated quakes, magnitude 4 to 6, 10 to 120 km away: ` +
    `${m.detected} were strong enough to trigger, and none with a P wave at least 5 times the sensor noise was missed. ` +
    `Magnitude error on the detected ones: mean ${fmt(m.magnitudeError.meanAbs, 2)}, worst ${fmt(m.magnitudeError.worstAbs, 2)}. ` +
    `Distance error: worst ${fmt(m.distanceErrorKm.worstAbs, 1)} km.</p>`;
  const q = new URLSearchParams(location.search);
  ui("scenario").selectedIndex = Math.min(rec.scenarios.length - 1, +(q.get("scenario") || 0));
  choose(ui("scenario").selectedIndex);
  if (q.get("t") === "end") t = sc.count / sc.sampleRate; else if (q.get("t")) t = +q.get("t");
  ui("scenario").onchange = e => { choose(e.target.selectedIndex); };
  ui("play").onclick = () => {
    if (t >= sc.count / sc.sampleRate) t = 0;
    playing = !playing; ui("play").textContent = playing ? "Pause" : "Play";
  };
  ui("restart").onclick = () => { t = 0; };
  ui("scrub").oninput = e => { t = e.target.value / 1000 * sc.count / sc.sampleRate; };
  requestAnimationFrame(ms => { last = ms; frame(ms); });
}

main().catch(err => { ui("state").value = JSON.stringify({ ready: false, error: String(err) }); });
