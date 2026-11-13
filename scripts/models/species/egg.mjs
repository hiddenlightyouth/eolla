// 알. 모든 종족이 같은 알에서 태어난다(docs/eolla-rules.md 2절). 알 색은 펫 색을 따른다.
// 무료 알은 9색 중 무작위라 무엇이 나올지 모른다. 유료로 고른 알은 그 품종 털색에 금빛 별(badge)이 붙는다.
import { builder } from '../voxel.mjs'
import { FACE } from '../face.mjs'

function eggModel(o) {
  const b = builder()
  const HW = [2, 3, 4, 4, 5, 5, 5, 5, 4, 4, 3, 2, 1]
  const CAP = 7
  const inside = (x, y, z) => y >= 0 && y < HW.length && Math.abs(x) <= HW[y] && Math.abs(z) <= HW[y] && !(Math.abs(x) === HW[y] && Math.abs(z) === HW[y])
  const spot = (x, y, z) => ((x * 73856093) ^ (y * 19349663) ^ (z * 83492791)) >>> 0
  for (let y = 0; y < HW.length; y++)
    for (let x = -HW[y]; x <= HW[y]; x++)
      for (let z = -HW[y]; z <= HW[y]; z++) {
        if (!inside(x, y, z)) continue
        if ([[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]].every(([dx, dy, dz]) => inside(x + dx, y + dy, z + dz))) continue
        b.put(x, y, z, y > 0 && spot(x, y, z) % 10 === 0 ? 'body' : 'belly', y >= CAP ? 'cap' : 'body')
      }
  
  for (let y = 1; y < HW.length; y++) {
    const lo = HW[y - 1], hi = HW[y]
    if (hi < lo) for (let k = -hi; k <= hi; k++) for (const [x, z] of [[k, lo], [k, -lo], [lo, k], [-lo, k]]) if (inside(x, y - 1, z)) b.half(x, y - 0.25, z, [1, 0.5, 1], 'belly', y - 1 >= CAP ? 'cap' : 'body')
    if (hi > lo) for (let k = -lo; k <= lo; k++) for (const [x, z] of [[k, hi], [k, -hi], [hi, k], [-hi, k]]) if (inside(x, y, z)) b.half(x, y - 0.75, z, [1, 0.5, 1], 'belly', 'body')
  }
  
  const F = 5.54
  const zig = [[-4, 6.7], [-3, 7.2], [-2, 6.6], [-1, 7.2], [0, 6.6], [1, 7.2], [2, 6.6], [3, 7.2], [4, 6.7]]
  for (let i = 0; i < zig.length - 1; i++) {
    const [x0, y0] = zig[i], [x1, y1] = zig[i + 1], len = Math.hypot(x1 - x0, y1 - y0)
    b.half((x0 + x1) / 2, (y0 + y1) / 2, F, [len + 0.1, 0.16, 0.08], 'line', 'crack', [0, 0, Math.atan2(y1 - y0, x1 - x0)])
  }
  for (const sd of [-1, 1]) for (let i = 0; i < zig.length - 1; i++) {
    const [z0, y0] = zig[i], [z1, y1] = zig[i + 1], len = Math.hypot(z1 - z0, y1 - y0)
    b.half(sd * F, (y0 + y1) / 2, -(z0 + z1) / 2, [0.08, 0.16, len + 0.1], 'line', 'crack2', [-Math.atan2(y1 - y0, -(z1 - z0)) * -1, 0, 0])
  }
  b.half(1.3, 6.1, F, [0.9, 0.16, 0.08], 'line', 'crack2', [0, 0, -1.1])
  
  // 유료 품종 알의 금빛 표시: 알 앞면 가운데의 작은 별(앱이 유료 알일 때만 보인다, PetScene "badge").
  for (const [x, y, w, h] of [[0, 4.5, 0.5, 2.1], [0, 4.5, 2.1, 0.5], [0, 4.5, 1.1, 1.1]]) b.half(x, y, 5.56, [w, h, 0.12], 'gold', 'badge')
  b.half(0, CAP - 0.45, 0, [9, 0.1, 9], 'line', 'peek')
  // 금 사이로 내다보는 눈. 얼굴 공식과 같은 점 눈이다.
  for (const sd of [-1, 1]) b.half(sd * 1.5, CAP + 0.5, 2.4, [FACE.eye[0], FACE.eye[1], 0.3], 'eye', 'peek')
  return { b }
}

export const egg = [
  {
    id: 'egg', name: '공통', stage: 'egg', make: eggModel,
    pivots: { cap: [0, 7, 0] },
    o: { head: { x: 0, y0: 3, y1: 3, z0: 0, z1: 0 } },
  },
]
