import fs from 'node:fs';
import vm from 'node:vm';

// 사용자가 제공한 단계별 시안에서 블록 좌표와 부위 축을 추출한다.
const source = fs.readFileSync(process.argv[2] ?? new URL('./pet-model-definitions.js', import.meta.url), 'utf8');
const start = source.indexOf('function builder()');
const marker = source.indexOf('const R = new THREE.WebGLRenderer');
const end = marker < 0 ? source.length : marker;
if (start < 0 || end < start) throw new Error('지원하는 단계별 시안 형식이 아닙니다.');
const poses = fs.readFileSync(new URL('./pet-poses.js', import.meta.url), 'utf8');
const extract = `
SPECIES.flatMap(sp => {
  const sit = (sp.make ?? adultSit)(sp.o);
  const { b } = sit;
  const H = sp.o.head;
  const arm = sp.o.arm ?? { x: 3, top: 10, z: 3, w: 1 };
  const lz = y => Math.round(leanZ(sp.o, y));
  const cellsOf = (b) => [...b.cells.values(), ...b.extras].map(c => ({
    p: [c.x, c.y, c.z], s: c.s, slot: c.slot, part: c.part ?? 'body', ...(c.rot ? { r: c.rot } : {})
  }));
  const model = {
    id: sp.id, name: sp.name, yaw: sp.yaw ?? 0.5, ...(sp.o.tone ? { tone: sp.o.tone } : {}),
    pivots: {
      body: [0, 0, 0], head: [0, H.y0, (H.z0 + H.z1) / 2 + lz(H.y0)],
      tail: [0, 1, -4], frill: [0, sp.o.frillY ?? 19, -3 + lz(sp.o.frillY ?? 19)],
      dewlap: [0, 14, 5 + lz(14)], beard: [0, 10.5, 3 + lz(10.5)],
      mouth: [0, H.y0, H.z1 + lz(H.y0)], ...(sp.pivots ?? {}),
      crack: [0,0,0], crack2: [0,0,0], peek: [0,0,0],
      armL: [-(arm.x + arm.w / 2), arm.top, arm.z + arm.w / 2 + lz(arm.top)],
      armR: [arm.x + arm.w / 2, arm.top, arm.z + arm.w / 2 + lz(arm.top)]
    },
    cells: cellsOf(b)
  };
  if (sp.id === 'egg') return [model];
  // 걷기 자세(pet-poses.js). 머리 장식의 축은 머리와 같은 만큼 옮긴다.
  const walk = walkPose(sp, sit);
  const moved = Object.fromEntries(['head', 'frill', 'dewlap', 'beard', 'mouth'].map(k => [k, walk.shift(model.pivots[k])]));
  // 잠 자세(pet-poses.js). C자로 웅크리고 꼬리로 감싼다.
  const sleep = sleepPose(sp, sit);
  const slept = Object.fromEntries(['head', 'frill', 'dewlap', 'beard', 'mouth'].map(k => [k, sleep.shift(model.pivots[k])]));
  return [model, {
    id: sp.id + '-walk', name: sp.name, yaw: 1.15, ...(sp.o.tone ? { tone: sp.o.tone } : {}),
    pivots: { body: [0, 0, 0], ...moved, tail: walk.tailPivot, ...walk.legPivots },
    cells: cellsOf(walk.b)
  }, {
    id: sp.id + '-sleep', name: sp.name, yaw: 0.5, ...(sp.o.tone ? { tone: sp.o.tone } : {}),
    pivots: { body: [0, 0, 0], ...slept, tail: sleep.tailPivot },
    cells: cellsOf(sleep.b)
  }];
})`;
const models = vm.runInNewContext(source.slice(start, end) + '\n' + poses + '\n' + extract, {}, { timeout: 10000 });

// 감은 눈(eyesClosed): 머리의 눈 블록(eye, shine) 위에 몸 색 눈꺼풀을 덮고 아래쪽에 가는 선을 긋는다.
// 눈 블록은 머리 표면의 일부라 숨기면 구멍이 나므로, 눈을 지우는 대신 덮는다. 평소에는 숨기고 깜빡일 때만 보인다.
// 머리 축을 그대로 써서 고개를 돌려도 함께 움직인다. 모든 종족이 같은 방식으로 만든다.
function addEyelids(model) {
  const eyes = model.cells.filter(c => c.part === 'head' && (c.slot === 'eye' || c.slot === 'shine'));
  if (!eyes.length) return;
  // 왼눈과 오른눈은 두 눈 사이 가운데를 기준으로 나눈다. 잠 자세처럼 머리를 옆으로 옮긴 모델에서도 두 눈이 섞이지 않는다.
  const middle = (Math.min(...eyes.map(c => c.p[0])) + Math.max(...eyes.map(c => c.p[0]))) / 2;
  for (const side of [-1, 1]) {
    const cells = eyes.filter(c => Math.sign(c.p[0] - middle) === side);
    if (!cells.length) continue;
    // 눈꺼풀은 눈 블록마다 한 칸씩 덮는다. 몸을 앞으로 기울인 성체는 눈 블록마다 깊이가 달라서, 평평한 판 한 장으로 덮으면 옆면이 삐져나와 깨져 보인다.
    for (const c of cells) model.cells.push({ p: [c.p[0], c.p[1], c.p[2] + c.s[2] / 2 + 0.012], s: [c.s[0], c.s[1], 0.02], slot: 'body', part: 'eyesClosed' });
    // 감은 눈의 선: 눈 너비보다 조금 짧게 그어 두 눈이 이어져 한 줄(입처럼)로 보이지 않게 한다.
    const lo = k => Math.min(...cells.map(c => c.p[k] - c.s[k] / 2));
    const hi = k => Math.max(...cells.map(c => c.p[k] + c.s[k] / 2));
    const [x0, x1, y0, y1] = [lo(0), hi(0), lo(1), hi(1)];
    const lineY = y0 + (y1 - y0) * 0.32;
    const row = cells.filter(c => Math.abs(c.p[1] - lineY) <= c.s[1] / 2 + 0.01);
    const front = Math.max(...(row.length ? row : cells).map(c => c.p[2] + c.s[2] / 2));
    model.cells.push({ p: [(x0 + x1) / 2, lineY, front + 0.08], s: [(x1 - x0) * 0.8, 0.26, 0.06], slot: 'eye', part: 'eyesClosed' });
  }
  model.pivots.eyesClosed = model.pivots.head;
}
models.forEach(addEyelids);

// 볼(cheek)과 혀(tongue). 볼은 두 눈 바로 아래 바깥쪽 머리 표면에 붙는 분홍 점으로 늘 보인다.
// 혀는 머리 앞 아래에서 앞으로 나오는 가는 막대로, 평소에는 숨기고 쉬는 동안의 혀 날름 동작에서만 보인다.
// 둘 다 머리 축을 따라 움직이고, 눈이 있는 모든 모델에 같은 방식으로 만든다.
function addCheeksAndTongue(model) {
  const head = model.cells.filter(c => c.part === 'head');
  const eyes = head.filter(c => c.slot === 'eye' || c.slot === 'shine');
  if (!eyes.length) return;
  // (x, y) 위치에서 머리 표면의 가장 앞쪽 z. 앞으로 기울어진 성체도 표면에 딱 붙게 한다.
  const frontAt = (x, y) => {
    const hits = head.filter(c => Math.abs(c.p[0] - x) <= c.s[0] / 2 + 0.01 && Math.abs(c.p[1] - y) <= c.s[1] / 2 + 0.01);
    return hits.length ? Math.max(...hits.map(c => c.p[2] + c.s[2] / 2)) : null;
  };
  const middle = (Math.min(...eyes.map(c => c.p[0])) + Math.max(...eyes.map(c => c.p[0]))) / 2;
  for (const side of [-1, 1]) {
    const cells = eyes.filter(c => Math.sign(c.p[0] - middle) === side);
    if (!cells.length) continue;
    const x0 = Math.min(...cells.map(c => c.p[0] - c.s[0] / 2)), x1 = Math.max(...cells.map(c => c.p[0] + c.s[0] / 2));
    const y0 = Math.min(...cells.map(c => c.p[1] - c.s[1] / 2));
    const w = Math.min(1.2, (x1 - x0) * 0.75);
    // 눈 아래 바깥쪽: 왼눈은 왼쪽 끝, 오른눈은 오른쪽 끝에 맞춘다.
    const x = side < 0 ? x0 + w / 2 - 0.15 : x1 - w / 2 + 0.15;
    const y = y0 - 0.55;
    const z = frontAt(x, y);
    if (z === null) continue;
    model.cells.push({ p: [x, y, z + 0.015], s: [w, 0.6, 0.03], slot: 'cheek', part: 'cheek' });
  }
  model.pivots.cheek = model.pivots.head;
  // 혀: 두 눈 사이 가운데, 머리 아래쪽 앞면에서 시작한다. 축을 혀 뿌리에 둬서 앞뒤로 늘였다 줄인다.
  const near = head.filter(c => Math.abs(c.p[0] - middle) <= 1.01);
  const bottom = Math.min(...near.map(c => c.p[1] - c.s[1] / 2)) + 0.55;
  const root = frontAt(middle, bottom);
  if (root === null) return;
  model.cells.push({ p: [middle, bottom, root + 0.6], s: [0.7, 0.28, 1.2], slot: 'tongue', part: 'tongue' });
  model.pivots.tongue = [middle, bottom, root];
}
models.forEach(addCheeksAndTongue);
fs.writeFileSync(process.argv[3] ?? 'eolla/Resources/pet-models.json', JSON.stringify(models));
console.log(`Imported ${models.length} models`);
