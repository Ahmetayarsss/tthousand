// test/veri/cevirme_threejs.json'ı üretir: kart çevirme sahnesi three.js'in kendisiyle kurulur (tests/cevirme.test.js'teki
// ucBoyut'un aynısı), her köşe noktasının ekrandaki yeri yazılır. cevirme_test.dart Dart hesabını bununla karşılaştırır.
// Çalıştır (repo kökünden): node flutter/test/veri/cevirme_uret.js
const fs = require("fs"), path = require("path");
const THREE = require(path.join(__dirname, "..", "..", "..", "tests", "cevirme", "three.min.js"));

function ucBoyut(W, H, rx, p, ox, oy) {
  const PAD = 64, CW = W + 2 * PAD, CH = H + 2 * PAD;
  const geo = new THREE.PlaneGeometry(W, H, 64, 1), base = geo.attributes.position.array.slice();
  const mesh = new THREE.Mesh(geo, new THREE.MeshBasicMaterial());
  const s = rx >= 0.5 ? -1 : 1;
  mesh.position.x = -s * W / 2;
  const grp = new THREE.Group(); grp.add(mesh);
  const sc = new THREE.Scene(); sc.add(grp);
  const cam = new THREE.PerspectiveCamera(40, CW / CH, 1, 8000);
  const D = (CH / 2) / Math.tan(20 * Math.PI / 180);
  cam.position.set(0, 0, D); cam.lookAt(0, 0, 0); cam.updateProjectionMatrix();
  const smooth = (x) => { x = Math.max(0, Math.min(1, x)); return x * x * (3 - 2 * x); };
  const ease = smooth(p), ang = ease * Math.PI;
  grp.rotation.y = s * ang;
  const rec = smooth((p - 0.5) / 0.5);
  grp.position.x = s * W * (0.5 - rec);
  const phi = Math.sin(p * Math.PI) * 0.75, pos = geo.attributes.position.array, N = geo.attributes.position.count;
  if (phi < 1e-4) { for (let i = 0; i < N * 3; i++) pos[i] = base[i]; }
  else { const R = W / phi; for (let v = 0; v < N; v++) { const x0 = base[v * 3], th = (x0 / W) * phi; pos[v * 3] = R * Math.sin(th); pos[v * 3 + 2] = R * Math.cos(th) - R; } }
  sc.updateMatrixWorld(true); cam.updateMatrixWorld(true);
  const out = [];
  for (let v = 0; v < N; v++) {
    const q = new THREE.Vector3(pos[v * 3], pos[v * 3 + 1], pos[v * 3 + 2]);
    mesh.localToWorld(q); q.project(cam);
    out.push(+(ox - PAD + (q.x + 1) / 2 * CW).toFixed(5), +(oy - PAD + (1 - q.y) / 2 * CH).toFixed(5));
  }
  return { W, H, rx, p, ox, oy, noktalar: out, arka: ang >= Math.PI / 2 };
}

const ORNEKLER = [[366, 600], [342, 520], [410, 700]];
const ANLAR = [0, 0.05, 0.2, 0.33, 0.5, 0.61, 0.75, 0.9, 0.97, 1];
const out = [];
for (const [W, H] of ORNEKLER) for (const rx of [0.2, 0.8]) for (const p of ANLAR) out.push(ucBoyut(W, H, rx, p, 12, 140));
fs.writeFileSync(path.join(__dirname, "cevirme_threejs.json"), JSON.stringify(out));
console.log(out.length + " sahne yazıldı");
