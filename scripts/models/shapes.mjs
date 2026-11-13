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
  // 바닥으로 절반쯤 가서 벌린 뒷발 밖으로 나온 뒤에 솟는다. 끝은 안쪽으로 살짝 말린다.
  const at = (along, up, back) => [x + side * L1 * along, y + L1 * up * rise, z - back]
  return [[x, y, z], at(0.25, 0, 1.4), at(0.5, 0, 2.4), at(0.66, 0.03, 2.2), at(0.76, 0.12, 1.4), at(0.8, 0.22, 0.4), at(0.76, 0.3, -0.4)]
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
