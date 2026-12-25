// 여러 종족이 같이 쓰는 몸 부품: 기울기, 꼬리 선, 발.
// 종족 고유의 몸은 species/ 아래 파일이 만들고, 여기에는 모양이 같은 부품만 둔다.

export function leanZ(o, y) { return o.lean ? Math.max(0, y - 2) * o.lean : 0 }

// 앉은 모델의 꼬리 길(잡아따 도마뱀의 꼬리를 따름): 엉덩이에서 나와 바닥을 따라 옆으로 길게 깔렸다가 끝이 말려 올라간다.
// 예전에는 몸 옆을 돌아 앞까지 바닥으로 감쌌는데, 몸에 가려 짧아 보이고 흔들릴 때 몸과 겹쳐 깨져 보였다.
// 종마다 적어 둔 길(tailPts)의 뿌리와 길이만 가져와 길이에 비례해 새로 그린다. 긴 꼬리 종은 덜 늘려 화면 밖으로 나가지 않게 한다.
// side가 -1이면 왼쪽으로 뻗는다. 옆모습에 가깝게 돌려 세운 종(이구아나)은 오른쪽 꼬리가 몸에 가려서 왼쪽으로 낸다.
export function sideTail(pts, side = 1, o = {}) {
  let total = 0
  for (let i = 1; i < pts.length; i++) total += Math.hypot(...[0, 1, 2].map((k) => pts[i][k] - pts[i - 1][k]))
  // 길이는 단계마다 정한 값(o.len, 어른일수록 길다)을 먼저 쓰고, 없으면 적어 둔 길에서 잰다.
  const L = o.len ?? Math.min(24, 5 + total * 0.8)
  const [x0, y, z] = pts[0]
  const x = side * x0, L1 = L
  // 끝은 머리 아래 끝(o.maxY)보다 높이 솟지 않는다(비율 상한, docs/eolla-rules.md 4절).
  const rise = o.maxY ? Math.min(1, (o.maxY - y) / (L1 * 0.38)) : 1
  // 바닥으로 절반쯤 가서 벌린 뒷발 밖으로 나온 뒤에 솟는다. 끝은 위로 살짝만 휜다.
  // 끝을 몸 쪽으로 꺾어 말면 한 칸 굵기 끝이 계단처럼 갈라져 손가락처럼 보였다(2026-11-22, 디자인 점검).
  const at = (along, up, back) => [x + side * L1 * along, y + L1 * up * rise, z - back]
  return [[x, y, z], at(0.25, 0, 1.4), at(0.5, 0, 2.4), at(0.66, 0.03, 2.2), at(0.78, 0.11, 1.4), at(0.86, 0.2, 0.8)]
}

export function tailLine(b, pts, w0, w1, paintAt, part = 'tail') {
  const seg = []
  let total = 0
  for (let i = 1; i < pts.length; i++) {
    const l = Math.hypot(...[0, 1, 2].map((k) => pts[i][k] - pts[i - 1][k]))
    seg.push(l)
    total += l
  }
  for (let d = 0; d <= total; d += 0.35) {
    let r = d, i = 0
    while (i < seg.length - 1 && r > seg[i]) { r -= seg[i]; i++ }
    const f = seg[i] ? Math.min(1, r / seg[i]) : 0
    const p = [0, 1, 2].map((k) => pts[i][k] + (pts[i + 1][k] - pts[i][k]) * f)
    const t = d / total
    const w = Math.max(1, Math.round(w0 + (w1 - w0) * t))
    const x0 = Math.round(p[0] - (w - 1) / 2), y0 = Math.max(0, Math.round(p[1] - (w - 1) / 2)), z0 = Math.round(p[2] - (w - 1) / 2)
    for (let dx = 0; dx < w; dx++)
      for (let dy = 0; dy < w; dy++)
        for (let dz = 0; dz < w; dz++) b.put(x0 + dx, y0 + dy, z0 + dz, paintAt ? paintAt(t, dy === w - 1) : dy === w - 1 && Math.floor(t * 8) % 2 ? 'stripe' : 'body', part)
  }
}

export function feet(b, x, z, s, pads, part) {
  b.half(x, 0, z - 0.2, [2.2, 0.8, 1.2], 'body', part)
  for (const [dx, dz] of [[-1.25, -0.1], [-0.65, 0.35], [0, 0.55], [0.65, 0.35], [1.25, -0.1]]) {
    b.half(x + dx, 0, z + 0.5 + dz, [0.45, 0.7, 1.1], 'body', part)
    b.half(x + dx * 1.15, 0.05, z + 1.15 + dz, pads ? [0.62, 0.5, 0.5] : [0.4, 0.4, 0.45], pads ? 'belly' : 'stripe', part)
  }
}

// 둥근 머리(도마뱀, 고양이, 강아지 공용). H는 머리 상자(x 반폭, y0에서 y1, z0에서 z1)와 모서리 반지름 r, 아래 모서리 반지름 rb.
// paint(x, y, z, top)이 칸마다 색 역할을 정한다(top은 위가 비어 있는 칸). b.headTop(x, z)으로 그 자리 머리 윗면 높이를 돌려준다.
export function roundHead(b, H, paint) {
  // 둥근 머리: 정면에서 본 네 모서리와 위 뒤 모서리를 반지름 r로 깎는다. 얼굴 앞면은 평평하게 둬서 눈과 볼이 딱 붙는다.
  const r = H.r ?? 2, rb = H.rb ?? 1.2
  const inHead = (x, y, z) => {
    // 위 모서리와 뒤 모서리는 반지름 r, 아래 모서리는 반지름 rb로 깎는다. 모서리마다 자기 반지름 안쪽 거리를 따로 잰다.
    // (아래 모서리 거리를 r 기준 dx로 재면 아래가 아닌 줄까지 양옆 한 줄이 깎여 머리가 좁아지고 볼이 삐져나왔다.)
    const dx = Math.max(0, Math.abs(x) - (H.x - r)), dxb = Math.max(0, Math.abs(x) - (H.x - rb))
    const dt = Math.max(0, y - (H.y1 - r)), db = Math.max(0, (H.y0 + rb) - y)
    const dz = Math.max(0, (H.z0 + r) - z)
    return dx * dx + dt * dt <= r * r + 0.3 && dxb * dxb + db * db <= rb * rb + 0.3 && dz * dz + dt * dt <= r * r + 0.3 && dz * dz + dx * dx <= r * r + 0.3
  }
  for (let x = -H.x; x <= H.x; x++)
    for (let y = H.y0; y <= H.y1; y++)
      for (let z = H.z0; z <= H.z1; z++) {
        if (!inHead(x, y, z)) continue
        b.put(x, y, z, paint(x, y, z, !inHead(x, y + 1, z)), 'head')
      }
  b.headTop = (x, z) => { let y = H.y1; while (y > H.y0 && !inHead(x, y, z)) y--; return y }
  // 계단처럼 깎인 모서리의 안쪽 꺾인 자리에 반 칸 블록을 채워 둥글게 이어지게 한다(정면과 옆면 모두).
  const has = (x, y, z) => x >= -H.x && x <= H.x && y >= H.y0 && y <= H.y1 && z >= H.z0 && z <= H.z1 && inHead(x, y, z)
  for (let x = -H.x; x <= H.x; x++)
    for (let y = H.y0; y <= H.y1; y++)
      for (let z = H.z0; z <= H.z1; z++) {
        if (has(x, y, z)) continue
        const sy = y > (H.y0 + H.y1) / 2 ? 1 : -1, sx = Math.sign(x), slot = y === H.y0 ? 'belly' : 'body'
        if (sx && has(x - sx, y, z) && has(x, y - sy, z)) b.half(x - sx * 0.25, y - sy * 0.25, z, [0.5, 0.5, 1], slot, 'head')
        else if (has(x, y, z + 1) && has(x, y - sy, z)) b.half(x, y - sy * 0.25, z + 0.25, [1, 0.5, 0.5], slot, 'head')
      }
}

// 둥근 발(고양이, 강아지). 도마뱀 발(feet)과 같은 자리에 놓는다. 발바닥은 밝은 배 색, 앞쪽에 발가락 선 셋.
export function paw(b, x, z, s, pads, part) {
  b.half(x, 0.1, z + 0.2, [1.9, 0.9, 1.6], 'belly', part)
  for (const dx of [-0.6, 0, 0.6]) b.half(x + dx, 0.5, z + 0.95, [0.1, 0.5, 0.4], 'toe', part)
}

// 둥근 꼬리(FB-17). 조절점을 Catmull-Rom 곡선으로 부드럽게 잇고, 곡선을 따라 반지름 radius(t)인 공이 지나간 칸을 채운다.
// 네모 단면을 잇는 tailLine은 굵어질수록 벽돌을 쌓은 것처럼 보였다. 공 안에 거의 들어오는 겉 칸은 반 칸 블록으로 둬 겉이 말랑하게 보인다.
// paintAt(t, up, s): t는 뿌리 0에서 끝 1, up은 그 칸이 곡선보다 얼마나 위에 있는지, s는 뿌리에서부터 측정한 길이(칸)다.
export function roundTail(b, ctrl, radius, paintAt, part = 'tail') {
  const P = [ctrl[0], ...ctrl, ctrl[ctrl.length - 1]]
  const pts = []
  for (let i = 1; i < P.length - 2; i++)
    for (let n = 0; n < 16; n++) {
      const u = n / 16, u2 = u * u, u3 = u2 * u
      pts.push([0, 1, 2].map((d) => 0.5 * (2 * P[i][d] + (-P[i - 1][d] + P[i + 1][d]) * u + (2 * P[i - 1][d] - 5 * P[i][d] + 4 * P[i + 1][d] - P[i + 2][d]) * u2 + (-P[i - 1][d] + 3 * P[i][d] - 3 * P[i + 1][d] + P[i + 2][d]) * u3)))
    }
  pts.push(ctrl[ctrl.length - 1])
  const len = [0]
  for (let i = 1; i < pts.length; i++) len.push(len[i - 1] + Math.hypot(...[0, 1, 2].map((d) => pts[i][d] - pts[i - 1][d])))
  const total = len[len.length - 1]
  const S = pts.map((p, i) => ({ p, t: len[i] / total, s: len[i], r: radius(len[i] / total) }))
  const lo = [0, 1, 2].map((d) => Math.floor(Math.min(...S.map((q) => q.p[d] - q.r))))
  const hi = [0, 1, 2].map((d) => Math.ceil(Math.max(...S.map((q) => q.p[d] + q.r))))
  const soft = []
  for (let x = lo[0]; x <= hi[0]; x++)
    for (let y = Math.max(0, lo[1]); y <= hi[1]; y++)
      for (let z = lo[2]; z <= hi[2]; z++) {
        let best = null
        for (const q of S) {
          const m = q.r - Math.hypot(x - q.p[0], y - q.p[1], z - q.p[2])
          if (!best || m > best.m) best = { m, q }
        }
        const slot = paintAt ? paintAt(best.q.t, y - best.q.p[1], best.q.s) : 'body'
        if (best.m >= 0) b.put(x, y, z, slot, part)
        else if (best.m > -0.42) soft.push({ x, y, z, q: best.q.p, slot })
      }
  // 겉의 반 칸: 공 쪽으로 0.25칸 당긴다. 이미 채운 칸 자리는 건너뛴다.
  for (const c of soft) {
    if (b.cells.has(`${c.x},${c.y},${c.z}`)) continue
    const off = [c.x - c.q[0], c.y - c.q[1], c.z - c.q[2]].map((v) => (Math.abs(v) > 0.3 ? -Math.sign(v) * 0.25 : 0))
    if (!off.some(Boolean)) continue
    b.half(c.x + off[0], c.y + off[1], c.z + off[2], [off[0] ? 0.5 : 1, off[1] ? 0.5 : 1, off[2] ? 0.5 : 1], c.slot, part)
  }
}

// 편 날개: 날거나 파닥일 때만 보인다. 앱이 접은 날개(armL, armR)를 숨기고 바꿔 보인다. 어깨에서 손목까지(wingL, wingR)와 손목에서 꺾이는 끝(tipL, tipR) 두 마디다.
// 접은 날개 판을 그대로 옆으로 돌리면 팔에 낀 막대처럼 보여 새의 날갯짓으로 읽히지 않았다. 깃이 부채처럼 벌어져야 한다.
// 윗면은 갈색 덮깃과 진한 깃, 아랫면은 밝은 색이다. 위아래로 저을 때 두 면이 번갈아 보여 파닥이는 것이 또렷하다.
export function spreadWing(b, F, s, pivots) {
  const [rx, ry, rz] = F.root, side = s < 0 ? 'L' : 'R', half = F.chord / 2
  // 뿌리 앞이 dx, dz인 판 한 장. 윗면과 아랫면을 다른 색으로 겹친다. 두께는 앞 가장자리가 가장 두껍다.
  const plate = (part, x, z, w, d, thick, top, under, turn = 0) => {
    b.half(s * x, ry + thick * 0.2, z, [w, thick * 0.6, d], top, part, [0, -s * turn, 0])
    b.half(s * x, ry - thick * 0.3, z, [w - 0.06, thick * 0.4, d - 0.06], under, part, [0, -s * turn, 0])
  }
  const front = rz + half
  plate('wing' + side, rx + F.arm / 2, front - F.chord * 0.22, F.arm + 0.5, F.chord * 0.44, 0.9, 'body', 'belly')
  plate('wing' + side, rx + F.arm / 2, front - F.chord * 0.7, F.arm + 0.4, F.chord * 0.6, 0.66, 'body', 'belly')
  F.quill.forEach((l, i) => {
    const w = F.arm / F.quill.length
    plate('wing' + side, rx + w * (i + 0.5), front - F.chord - l / 2 + 0.15, w * 0.96, l + 0.3, 0.42, 'mark', 'body')
  })
  // 날개 흰 줄. 덮깃과 진한 깃 사이를 지난다. 아기는 두지 않는다(접은 날개와 같다).
  const wrist = rx + F.arm
  if (F.quill.length > 2) b.half(s * (rx + F.arm / 2 + 0.2), ry + 0.12, front - F.chord + 0.05, [F.arm + 0.3, 0.5, 0.42], 'stripe', 'wing' + side)
  const tw = F.fan.at(-1)[0] + 0.3
  plate('tip' + side, wrist + tw / 2, front - F.chord * 0.25, tw, F.chord * 0.42, 0.78, 'body', 'belly', -0.12)
  plate('tip' + side, wrist + tw * 0.42, front - F.chord * 0.72, tw * 0.84, F.chord * 0.62, 0.6, 'body', 'belly', -0.12)
  F.fan.forEach(([x, z, a, l], i) => {
    const w = F.chord * 0.38
    plate('tip' + side, wrist + x + Math.sin(a) * l / 2, rz + z - Math.cos(a) * l / 2, w, l, 0.36 + i * 0.02, 'mark', 'body', a)
  })
  pivots['wing' + side] = [s * rx, ry, rz]
  pivots['tip' + side] = [s * wrist, ry, rz]
}
