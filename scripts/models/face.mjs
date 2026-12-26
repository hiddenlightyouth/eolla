// 얼라 얼굴 공식. 모든 종족이 이 파일 하나로 얼굴을 그린다(docs/eolla-rules.md 5절).
// 얼굴을 바꾸려면 FACE 값만 고치면 모든 종족, 모든 단계, 모든 자세에 함께 반영된다.

export const FACE = {
  eye: [1, 1.5], // 작은 세로 점 눈(가로, 세로 칸). 반짝임 없음
  cheek: [1.5, 0.7], // 진한 분홍 볼. 얼굴에서 가장 눈에 띄는 색
  cheekOut: 1, // 볼 가운데가 눈 가운데보다 바깥으로 떨어진 거리. 볼 바깥 끝이 머리 옆선 안에 들어와야 한다(삐져나오면 얼굴이 잘려 보임)
  cheekBelow: 1.05, // 볼 가운데가 눈 가운데보다 아래로 떨어진 거리
  lift: 0.03, // 얼굴 면에서 띄우는 두께(깜빡임 없이 보이게)
}

// 앉은 모델의 얼굴을 그린다. eye.x는 눈 가운데의 가로 위치(좌우 대칭), eye.y는 높이, front는 얼굴 앞면의 z.
// 눈은 머리(head) 부위, 볼은 볼(cheek) 부위라 자세가 바뀌어도 머리를 따라간다.
// nose가 있으면 두 눈 사이 아래에 작은 코를 붙인다(고양이 분홍, 강아지 검정).
export function drawFace(b, { eye, front, nose }) {
  const z = front + FACE.lift
  for (const s of [-1, 1]) {
    b.half(s * eye.x, eye.y, z, [FACE.eye[0], FACE.eye[1], 0.06], 'eye', 'head')
    b.half(s * (eye.x + FACE.cheekOut), eye.y - FACE.cheekBelow, z, [FACE.cheek[0], FACE.cheek[1], 0.06], 'cheek', 'cheek')
  }
  if (nose) b.half(0, eye.y - FACE.cheekBelow, z + (nose.z ?? 0), nose.s ?? [0.8, 0.5, 0.08], nose.slot ?? 'nose', 'head')
}

// 감은 눈(eyesClosed): 눈 위에 얼굴 색 눈꺼풀을 덮고 가는 선을 긋는다. 평소에는 숨기고 깜빡일 때와 잘 때만 보인다.
// 머리 축을 그대로 써서 고개를 돌려도 함께 움직인다.
// 눈꺼풀(lid)은 바로 뒤 얼굴 칸의 색을 따르고, 두 색에 걸치면 칸마다 나눈다. 몸 색으로만 칠하면 눈 둘레가 흰 웰시코기는 감은 눈이 주황색 네모로 보였다(EOLLA-381).
export function addEyelids(model) {
  const eyes = model.cells.filter(c => c.part === 'head' && c.slot === 'eye');
  if (!eyes.length) return;
  // 왼눈과 오른눈은 두 눈 사이 가운데를 기준으로 나눈다. 잠 자세처럼 머리를 옆으로 옮긴 모델에서도 두 눈이 섞이지 않는다.
  const middle = (Math.min(...eyes.map(c => c.p[0])) + Math.max(...eyes.map(c => c.p[0]))) / 2;
  const plane = eyes[0].p[2] - eyes[0].s[2] / 2; // 눈이 붙은 얼굴 앞면
  const face = model.cells.filter(c => c.part === 'head' && c.slot !== 'eye' && Math.abs(c.p[2] + c.s[2] / 2 - plane) < 0.01);
  const lid = (cell) => {
    const pieces = face.flatMap(c => {
      const [x0, y0] = [0, 1].map(k => Math.max(cell.p[k] - cell.s[k] / 2, c.p[k] - c.s[k] / 2));
      const [x1, y1] = [0, 1].map(k => Math.min(cell.p[k] + cell.s[k] / 2, c.p[k] + c.s[k] / 2));
      return Math.min(x1 - x0, y1 - y0) > 0.001 ? [{ ...cell, p: [(x0 + x1) / 2, (y0 + y1) / 2, cell.p[2]], s: [x1 - x0, y1 - y0, cell.s[2]], slot: c.slot }] : [];
    });
    if (pieces.every(c => c.slot === pieces[0].slot)) model.cells.push({ ...cell, slot: pieces[0]?.slot ?? 'body' });
    else model.cells.push(...pieces);
  };
  // 눈꺼풀을 스스로 그린 모델(눈이 비스듬한 면에 박힌 독수리)은 축만 정한다.
  const drawn = model.cells.some(c => c.part === 'eyesClosed');
  if (!drawn) for (const side of [-1, 1]) {
    const cells = eyes.filter(c => Math.sign(c.p[0] - middle) === side);
    if (!cells.length) continue;
    for (const c of cells) lid({ p: [c.p[0], c.p[1], c.p[2] + c.s[2] / 2 + 0.012], s: [c.s[0] + 0.1, c.s[1] + 0.1, 0.02], part: 'eyesClosed' });
    // 감은 눈의 선: 눈 아래쪽 3분의 1 높이에 눈보다 조금 넓게 긋는다.
    const lo = k => Math.min(...cells.map(c => c.p[k] - c.s[k] / 2));
    const hi = k => Math.max(...cells.map(c => c.p[k] + c.s[k] / 2));
    const [x0, x1, y0, y1] = [lo(0), hi(0), lo(1), hi(1)];
    const front = Math.max(...cells.map(c => c.p[2] + c.s[2] / 2));
    model.cells.push({ p: [(x0 + x1) / 2, y0 + (y1 - y0) * 0.32, front + 0.05], s: [(x1 - x0) * 1.2, 0.26, 0.04], slot: 'eye', part: 'eyesClosed' });
    // 시무룩한 눈(eyesDroop): 배고프거나 목마를 때 눈 위를 덮는 처진 눈꺼풀. 바깥쪽이 더 깊게 내려와 눈꼬리가 처져 보인다(2026-11-17).
    // 눈 바깥 절반은 위에서 55%, 안쪽 절반은 35%를 덮는다. 바깥은 얼굴 가운데(middle)에서 먼 쪽이다.
    const h = y1 - y0, mid = (x0 + x1) / 2
    const outer = side > 0 ? [mid, x1 + 0.05] : [x0 - 0.05, mid], inner = side > 0 ? [x0 - 0.05, mid] : [mid, x1 + 0.05]
    for (const [[a, b], depth] of [[outer, 0.55], [inner, 0.35]]) {
      lid({ p: [(a + b) / 2, y1 + 0.05 - (h * depth + 0.05) / 2, front + 0.03], s: [b - a, h * depth + 0.05, 0.04], part: 'eyesDroop' });
    }
  }
  model.pivots.eyesClosed = model.pivots.head;
  model.pivots.eyesDroop = model.pivots.head;
}

// 혀(tongue): 머리 앞 아래에서 앞으로 나오는 가는 막대. 평소에는 숨기고 도마뱀의 혀 날름 동작에서만 보인다.
// 입은 그리지 않는다(얼굴 공식). 종족 파일에서 tongue: true인 모델에만 붙인다.
export function addTongue(model) {
  const head = model.cells.filter(c => c.part === 'head');
  const eyes = head.filter(c => c.slot === 'eye');
  if (!eyes.length) return;
  const frontAt = (x, y) => {
    const hits = head.filter(c => c.slot !== 'eye' && Math.abs(c.p[0] - x) <= c.s[0] / 2 + 0.01 && Math.abs(c.p[1] - y) <= c.s[1] / 2 + 0.01);
    return hits.length ? Math.max(...hits.map(c => c.p[2] + c.s[2] / 2)) : null;
  };
  const middle = (Math.min(...eyes.map(c => c.p[0])) + Math.max(...eyes.map(c => c.p[0]))) / 2;
  // 코가 있는 종(고양이, 강아지)은 얼굴 앞쪽(코에서 1.3칸 안)만 본다. 갈기나 털 구름도 머리 부위라 함께 재면 혀가 털 속에 묻혔다(차우차우).
  const nose = model.cells.find(c => c.slot === 'nose');
  const near = head.filter(c => Math.abs(c.p[0] - middle) <= 1.01 && (!nose || c.p[2] + c.s[2] / 2 >= nose.p[2] - 1.3));
  const bottom = Math.min(...near.map(c => c.p[1] - c.s[1] / 2)) + 0.55;
  const root = frontAt(middle, bottom);
  if (root === null) return;
  model.cells.push({ p: [middle, bottom, root + 0.6], s: [0.7, 0.28, 1.2], slot: 'tongue', part: 'tongue' });
  model.pivots.tongue = [middle, bottom, root];
}
