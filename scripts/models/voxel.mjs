// 블록 모델을 쌓는 기본 도구. 모든 종족이 같이 쓴다.
// 칸은 1 x 1 x 1이고, 모서리는 반 칸 블록(extras)으로 깎아 말랑하게 보인다(docs/eolla-rules.md 3절).
export function builder() {
  const cells = new Map()
  const extras = []
  const key = (x, y, z) => `${x},${y},${z}`
  const put = (x, y, z, slot, part = 'body', force = false) => {
    const k = key(x, y, z)
    if (cells.has(k) && !force) return
    cells.set(k, { x, y, z, slot, part, s: [1, 1, 1] })
  }
  const half = (x, y, z, s, slot, part, rot) => extras.push({ x, y, z, slot, part, s, rot })
  const box = ([x0, x1], [y0, y1], [z0, z1], slotAt, part = 'body', o = {}) => {
    for (let x = x0; x <= x1; x++)
      for (let y = y0; y <= y1; y++)
        for (let z = z0; z <= z1; z++) {
          const ex = x === x0 || x === x1, ey = y === y0 || y === y1, ez = z === z0 || z === z1
          const ends = Number(ex) + Number(ey) + Number(ez)
          const slot = slotAt ? slotAt(x, y, z) : 'body'
          if (ends >= 2 && !(o.keepBottom && y === y0 && Number(ex) + Number(ez) < 2)) {
            const ox = x === x0 ? 0.25 : x === x1 ? -0.25 : 0
            const oy = y === y0 ? 0.25 : y === y1 ? -0.25 : 0
            const oz = z === z0 ? 0.25 : z === z1 ? -0.25 : 0
            half(x + ox, y + oy, z + oz, [ox ? 0.5 : 1, oy ? 0.5 : 1, oz ? 0.5 : 1], slot, part)
            continue
          }
          if (ends === 0 && !o.solid) continue
          put(x, y, z, slot, part)
        }
  }
  return { cells, extras, put, half, box }
}
