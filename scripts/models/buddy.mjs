// 거북 등 위의 친구(buddy 부위: 숲 정원 거북의 작은 새, 산호 정원 거북의 물고기)가 다닐 길을 미리 계산한다(EOLLA-263).
// 앱(PetSceneController.buddyPose)은 시간에 따라 이 길의 점 사이를 옮기고 돌리기만 해서 매 프레임 계산이 거의 없다.
// 길은 등 위의 나무, 버섯, 꽃, 산호와 거북 몸을 뚫지 않게 고르고, 앱과 같은 식으로 길을 따라가며 겹침을 다시 검사한다.
//
// 결과 { kind, center, path }
// 1. center: 친구가 도는 중심(새는 발 가운데, 물고기는 몸 가운데). 모델 좌표.
// 2. path: [x, y, z, yaw, dur, arc]의 목록. 점 i에서 점 i+1(끝에서 처음으로 돈다)까지 dur초에 간다.
//    가는 동안 위로 arc만큼 포물선을 그리고(새의 깡총), 방향(yaw, y축 라디안)은 hop이면 부드럽게(제자리에서 돌아설 때만 바뀐다), swim이면 고르게 돌린다.
//    같은 자리 두 점은 그 자리에서 쉬기다.
// 새는 +z(화면 쪽), 물고기는 +x를 보고 만들어졌다. 생성기가 친구 칸을 path[0] 자리로 옮겨 두므로, 움직임을 끈 화면에서도 길 위에 있다.

const EPS = 0.02
// 움직이는 부위(머리, 팔다리, 꼬리)는 고개를 돌리고 지느러미를 저으므로 넉넉히 비켜 간다.
const MOVING = new Set(['head', 'armL', 'armR', 'legFL', 'legFR', 'legBL', 'legBR', 'tail', 'eyesClosed', 'eyesDroop', 'cheek', 'tongue'])
const PAD = 0.8

const boxOf = (c, pad = 0) => {
  const s = c.s ?? [1, 1, 1]
  const r = c.rot ? Math.max(...s) / 2 : null
  return [0, 1, 2].map(i => {
    const h = (r ?? s[i] / 2) + pad
    return [[c.x, c.y, c.z][i] - h, [c.x, c.y, c.z][i] + h]
  })
}
const overlap = (a, b) => [0, 1, 2].every(i => a[i][0] < b[i][1] - EPS && b[i][0] < a[i][1] - EPS)

// 친구 칸을 center 기준으로 yaw만큼 돌려 (x, y, z)에 놓은 상자들. SceneKit y축 회전: x' = x cos + z sin, z' = -x sin + z cos.
// 위에서 본 돌린 직사각형(c 가운데, h 반 크기, 축 u와 v)과, 겹침을 빨리 거르는 감싸는 상자(box)를 같이 둔다.
function placed(local, x, y, z, yaw) {
  const co = Math.cos(yaw), si = Math.sin(yaw)
  return local.map(({ p, s }) => {
    const px = x + p[0] * co + p[2] * si, pz = z - p[0] * si + p[2] * co
    const sx = Math.abs(s[0] * co) + Math.abs(s[2] * si), sz = Math.abs(s[0] * si) + Math.abs(s[2] * co)
    const box = [[px - sx / 2, px + sx / 2], [y + p[1] - s[1] / 2, y + p[1] + s[1] / 2], [pz - sz / 2, pz + sz / 2]]
    return Object.assign(box, { c: [px, pz], h: [s[0] / 2, s[2] / 2], u: [co, -si], v: [si, co] })
  })
}
// 돌린 칸(m)과 곧은 칸(o)이 정말 겹치는지: 높이 구간과, 위에서 본 네 축(x, z, 돌린 두 축)의 분리축 검사.
function hits(m, o) {
  if (!overlap(m, o)) return false
  const oc = [(o[0][0] + o[0][1]) / 2, (o[2][0] + o[2][1]) / 2], oh = [(o[0][1] - o[0][0]) / 2, (o[2][1] - o[2][0]) / 2]
  const d = [oc[0] - m.c[0], oc[1] - m.c[1]]
  for (const ax of [m.u, m.v]) {
    const reach = m.h[0] * Math.abs(ax[0] * m.u[0] + ax[1] * m.u[1]) + m.h[1] * Math.abs(ax[0] * m.v[0] + ax[1] * m.v[1])
      + oh[0] * Math.abs(ax[0]) + oh[1] * Math.abs(ax[1])
    if (Math.abs(d[0] * ax[0] + d[1] * ax[1]) >= reach - EPS) return false
  }
  return true
}

// 앱(PetSceneController.buddyPose)과 같은 식. 길을 검사할 때 앱이 실제로 놓을 자리를 그대로 만든다.
export function poseAt(path, i, u, kind) {
  const a = path[i], b = path[(i + 1) % path.length]
  const ease = (t) => t * t * (3 - 2 * t)
  const turn = kind === 'hop' ? ease(u) : u
  let d = b[3] - a[3]
  while (d > Math.PI) d -= 2 * Math.PI
  while (d < -Math.PI) d += 2 * Math.PI
  return [a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u + a[5] * Math.sin(Math.PI * u), a[2] + (b[2] - a[2]) * u, a[3] + d * turn]
}

export function buddyPath(b, kind) {
  const all = [...b.cells.values(), ...b.extras]
  const mine = all.filter(c => c.part === 'buddy')
  if (!mine.length) return null
  const rest = all.filter(c => c.part !== 'buddy')
  const others = rest.map(c => boxOf(c, MOVING.has(c.part) ? PAD : 0))
  // 새가 디딜 수 있는 칸: 등딱지와 그 위의 이끼, 풀(머리, 다리 같은 움직이는 부위와 나무, 버섯, 꽃은 아니다).
  const ground = rest.filter(c => c.part === 'body' && ['moss', 'moss2', 'carapace', 'rim', 'streak'].includes(c.slot)).map(c => boxOf(c))
  const lo = [0, 1, 2].map(i => Math.min(...mine.map(c => boxOf(c)[i][0]))), hi = [0, 1, 2].map(i => Math.max(...mine.map(c => boxOf(c)[i][1])))
  // 새는 발 가운데(바닥), 물고기는 몸 가운데를 중심으로 돈다.
  const center = [(lo[0] + hi[0]) / 2, kind === 'hop' ? lo[1] : (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2]
  const local = mine.map(c => ({ p: [c.x - center[0], c.y - center[1], c.z - center[2]], s: c.s ?? [1, 1, 1] }))
  const clear = (x, y, z, yaw) => !placed(local, x, y, z, yaw).some(m => others.some(o => hits(m, o)))
  // 친구 바로 아래의 가장 높은 윗면. 나무 잎처럼 머리 위에 있는 칸은 세지 않는다.
  const under = (x, y, z, yaw, only = others) => {
    let top = -Infinity
    for (const m of placed(local, x, y, z, yaw)) for (const o of only) {
      if (o[0][0] < m[0][1] - EPS && m[0][0] < o[0][1] - EPS && o[2][0] < m[2][1] - EPS && m[2][0] < o[2][1] - EPS && o[1][1] <= y + 0.6) top = Math.max(top, o[1][1])
    }
    return top
  }
  // 길 여러 개(loops). 모두 같은 첫 점(집, yaw 0)에서 시작해 그 점으로 돌아온다. 앱은 한 바퀴를 마칠 때마다 다음 길을 무작위로 고른다.
  const loops = kind === 'hop' ? hopPath({ center, clear, under, all, ground }) : swimPath({ center, clear, under })
  for (const loop of loops) {
    verify(loop, kind, clear, under)
    if (loop[0].some((v, i) => i < 4 && Math.abs(v - loops[0][0][i]) > 1e-9)) throw new Error(`${kind} 길들의 첫 점이 다르다`)
  }
  const path = loops[0]
  // 친구 칸을 path[0] 자리와 방향으로 옮긴다(움직임을 끈 화면과 그림 도구도 길 위에 놓인다).
  // 첫 점은 만든 방향(yaw 0) 그대로라 칸을 옮기기만 한다. 앱은 yaw만큼 돌린다.
  const [x0, y0, z0, yaw0] = path[0]
  if (Math.abs(yaw0) > 1e-9) throw new Error(`${kind} 길의 첫 점은 만든 방향을 봐야 한다`)
  for (const c of mine) { c.x += x0 - center[0]; c.y += y0 - center[1]; c.z += z0 - center[2] }
  const round = (v) => Math.round(v * 1000) / 1000
  return { kind, center: [x0, y0, z0].map(round), path: path.map(p => p.map(round)), ...(loops.length > 1 ? { loops: loops.map(l => l.map(p => p.map(round))) } : {}) }
}

// 새: 등 위의 쉴 자리 몇 곳을 돌며 깡총깡총 옮겨 다닌다. 자리마다 잠깐 쉬고, 한 번 뛸 때 1칸 남짓 간다.
function hopPath({ center, clear, under, all, ground }) {
  const STEP = 0.5
  // 자리 후보: 어느 방향을 봐도 몸이 걸리지 않고, 발밑이 고른(가장 낮은 곳과 0.6 안) 곳. 높이는 발밑 윗면.
  const spots = new Map()
  const xs = all.map(c => c.x), zs = all.map(c => c.z)
  for (let x = Math.ceil(Math.min(...xs) / STEP) * STEP; x <= Math.max(...xs); x += STEP) for (let z = Math.ceil(Math.min(...zs) / STEP) * STEP; z <= Math.max(...zs); z += STEP) {
    // 어느 방향으로 돌아도 발이 파묻히지 않게, 여덟 방향 발밑 가운데 가장 높은 윗면에 선다. 잎처럼 높이 있는 칸은 빼고 잰다(+1.5).
    const yaws = [0, 1, 2, 3, 4, 5, 6, 7].map(k => k * Math.PI / 4)
    const y = Math.max(...yaws.map(yaw => under(x, center[1] + 1.5, z, yaw)))
    if (!Number.isFinite(y) || y < center[1] - 2) continue
    // 디딘 칸이 등딱지나 이끼여야 한다(머리 위나 다리 위에 서지 않는다).
    if (Math.max(...yaws.map(yaw => under(x, y, z, yaw, ground))) < y - EPS) continue
    const ok = yaws.every(yaw => clear(x, y, z, yaw) && flat(x, y, z, yaw))
    if (ok) spots.set(`${x},${z}`, { x, y, z })
  }
  function flat(x, y, z, yaw) {
    // 발밑 네 귀퉁이 아래에도 0.6 안에 윗면이 있어야 한다(등 비탈 끝에 떠 있지 않게).
    return [[-0.4, -0.4], [0.4, -0.4], [-0.4, 0.4], [0.4, 0.4]].every(([dx, dz]) => {
      const u = under(x + dx * Math.cos(yaw) + dz * Math.sin(yaw), y, z - dx * Math.sin(yaw) + dz * Math.cos(yaw), yaw, ground)
      return u >= y - 0.7
    })
  }
  if (!spots.size) throw new Error('새가 설 자리가 없다')
  // 첫 자리: 만든 자리에서 가장 가까운 곳(화면 쪽을 본다).
  // 등 꼭대기 근처만 쓴다. 테 쪽 비탈 자리는 등에서 미끄러져 보인다.
  const roof = Math.max(...[...spots.values()].map(s => s.y))
  for (const [k, s] of spots) if (s.y < roof - 1.2) spots.delete(k)
  const all8 = [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]
  const linked = (s, n) => n && Math.abs(n.y - s.y) <= 0.6
  const near = (list, x, z) => list.reduce((a, s) => Math.hypot(s.x - x, s.z - z) < Math.hypot(a.x - x, a.z - z) ? s : a)
  const home = near([...spots.values()], center[0], center[2])
  // 첫 자리와 이어진 자리만 남긴다(나무 줄기 너머로 끊긴 섬에는 가지 않는다).
  const reach = new Set([home]), todo = [home]
  while (todo.length) {
    const s = todo.pop()
    for (const [dx, dz] of all8) {
      const n = spots.get(`${s.x + dx * STEP},${s.z + dz * STEP}`)
      if (linked(s, n) && !reach.has(n)) { reach.add(n); todo.push(n) }
    }
  }
  const list = [...reach]
  // 쉴 자리 다섯: 첫 자리에서 시작해 등 둘레를 한 바퀴 돌도록, 가운데에서 본 각도 다섯 방향마다 가운데에서 2.5칸쯤 떨어진 자리.
  const a0 = Math.atan2(home.z, home.x)
  const stops = [home]
  for (let k = 1; k < 5; k++) {
    const a = a0 - k * 2 * Math.PI / 5
    const pick = list.filter(s => !stops.includes(s)).reduce((best, s) => {
      const score = Math.hypot(s.x - 2.5 * Math.cos(a), s.z - 2.5 * Math.sin(a))
      return !best || score < best.score ? { s, score } : best
    }, null)
    stops.push(pick.s)
  }
  // 자리 사이 길: 후보 칸을 잇는 최단 길(옆과 대각선 이웃, 높이 차 0.6 이하)을 찾아 1칸 남짓마다 디딘다.
  const route = (from, to) => {
    const key = (s) => `${s.x},${s.z}`, prev = new Map([[key(from), null]]), queue = [from]
    while (queue.length) {
      const s = queue.shift()
      if (s === to) break
      for (const [dx, dz] of [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]) {
        const n = spots.get(`${s.x + dx * STEP},${s.z + dz * STEP}`)
        if (!linked(s, n) || prev.has(key(n))) continue
        prev.set(key(n), s); queue.push(n)
      }
    }
    if (!prev.has(key(to))) throw new Error('새 쉴 자리 사이에 길이 없다')
    const cells = []
    for (let s = to; s; s = prev.get(key(s))) cells.unshift(s)
    // 1.2칸이 넘지 않고, 곧게 뛰는 동안 어느 방향을 봐도 걸리지 않을 때만 사이 칸을 건너뛴다.
    // 높은 곳으로 뛸 때는 높이 차만큼 더 높이 뛴다.
    const arcOf = (a, b) => 0.5 + Math.abs(b.y - a.y) * 1.2
    const hopClear = (a, b) => [1, 2, 3, 4, 5, 6, 7].every(k => {
      const u = k / 8, x = a.x + (b.x - a.x) * u, z = a.z + (b.z - a.z) * u, y = a.y + (b.y - a.y) * u + arcOf(a, b) * Math.sin(Math.PI * u)
      // 뛰는 동안 몸은 갈 쪽을 본다. 여유를 두어 45도 안의 방향도 본다.
      const dir = Math.atan2(b.x - a.x, b.z - a.z)
      return [-1, -0.5, 0, 0.5, 1].every(j => clear(x, y, z, dir + j * Math.PI / 4) && under(x, y, z, dir + j * Math.PI / 4) <= y + 0.05)
    })
    const steps = [cells[0]]
    let last = cells[0]
    for (let i = 1; i < cells.length; i++) {
      const next = cells[i + 1]
      if (!next || Math.hypot(next.x - last.x, next.z - last.z) > 1.2 || !hopClear(last, next)) { steps.push(cells[i]); last = cells[i] }
    }
    for (let i = 1; i < steps.length; i++) if (!hopClear(steps[i - 1], steps[i])) throw new Error(`새가 (${steps[i - 1].x}, ${steps[i - 1].z})에서 (${steps[i].x}, ${steps[i].z})로 뛰다 걸린다`)
    return steps.map((s, i) => ({ ...s, arc: i + 1 < steps.length ? arcOf(s, steps[i + 1]) : 0 }))
  }
  // 자리마다: 쉬기(제자리), 돌아서기(제자리), 뛰기. 뛰는 동안은 방향이 그대로라 몸이 공중에서 돌지 않는다.
  // 첫 자리에서는 화면 쪽(yaw 0)을 보고 쉬고, 한 바퀴 돌아오면 다시 화면 쪽으로 돌아선다.
  const wrap = (d) => { while (d > Math.PI) d -= 2 * Math.PI; while (d < -Math.PI) d += 2 * Math.PI; return d }
  const turnTime = (from, to) => 0.1 + 0.3 * Math.abs(wrap(to - from)) / Math.PI
  const tour = (order, rests) => {
    const out = []
    let facing = 0
    for (let k = 0; k < order.length; k++) {
      const steps = route(order[k], order[(k + 1) % order.length])
      for (let i = 0; i + 1 < steps.length; i++) {
        const a = steps[i], t = steps[i + 1]
        const yaw = facing + wrap(Math.atan2(t.x - a.x, t.z - a.z) - facing)
        if (i === 0) out.push([a.x, a.y, a.z, facing, rests[k], 0])
        out.push([a.x, a.y, a.z, facing, turnTime(facing, yaw), 0])
        out.push([a.x, a.y, a.z, yaw, 0.32, a.arc])
        facing = yaw
      }
    }
    const h = order[0]
    // 방향은 이어지는 값으로 두고(돌 때 짧은 쪽으로), 마지막에서 첫 점(0)으로 돌아올 때도 짧은 쪽으로 돈다.
    out.push([h.x, h.y, h.z, facing, turnTime(facing, 0), 0])
    return out
  }
  // 늘 같은 길로만 돌면 정해진 동선으로 보였다(사용자 의견, 2026-12-17). 한 바퀴 크게, 거꾸로 한 바퀴, 짧게 다녀오기 셋을 둔다.
  const [h, s1, s2, s3, s4] = stops
  return [
    tour([h, s1, s2, s3, s4], [2.4, 1.6, 3.0, 1.2, 2.0]),
    tour([h, s4, s3, s2, s1], [1.8, 2.6, 1.4, 2.2, 1.6]),
    tour([h, s1, s2], [3.0, 2.0, 1.4]),
    tour([h, s4, s3], [2.2, 1.6, 2.6]),
    tour([h, s2], [1.6, 2.8]),
  ]
}

// 물고기: 등 위를 타원으로 천천히 돈다. 산호 위를 지날 때는 산호를 넘어 올라가고, 비탈에서는 내려와 등을 따라 둥실거린다.
function swimPath({ center, clear, under }) {
  const N = 48
  // 타원 하나(가로 ax, 세로 az, 둥실거림 박자 bob 점마다 한 번, 빠르기 speed)를 만든다. 산호에 걸리면 null.
  const loop = (ax, az, bob, speed) => {
    // 시계 방향(위에서 볼 때)으로 돌아 앞(+z)을 지날 때 오른쪽(+x)으로 간다. 첫 점은 앞 가운데.
    const pts = []
    for (let k = 0; k < N; k++) {
      const phi = Math.PI / 2 - k * 2 * Math.PI / N
      pts.push([ax * Math.cos(phi), az * Math.sin(phi)])
    }
    const yawAt = (k) => {
      const a = pts[(k + N - 1) % N], b = pts[(k + 1) % N]
      return Math.atan2(-(b[1] - a[1]), b[0] - a[0])
    }
    // 각 점에서 몸 아래 윗면 + 0.9, 둥실거림을 더하고, 이웃 다섯 점의 가장 높은 값으로 고르게 잇는다.
    const need = pts.map(([x, z], k) => Math.max(under(x, center[1] + 6, z, yawAt(k)) + 0.9 + 0.75, center[1] - 2))
    // 높이가 갑자기 바뀌면 물고기가 툭 떨어져 보인다. 이웃 아홉 점의 평균으로 여러 번 고르되 필요한 높이 밑으로는 내려가지 않는다.
    let smooth = need.map((_, k) => Math.max(...[-2, -1, 0, 1, 2].map(d => need[(k + d + N) % N])))
    for (let pass = 0; pass < 6; pass++) {
      smooth = smooth.map((_, k) => Math.max(need[k], [-4, -3, -2, -1, 0, 1, 2, 3, 4].reduce((s, d) => s + smooth[(k + d + N) % N], 0) / 9))
    }
    const path = pts.map(([x, z], k) => [x, smooth[k] + Math.sin(k * 2 * Math.PI / bob) * 0.25, z, yawAt(k), 0, 0])
    for (let k = 0; k < N; k++) {
      const a = path[k], b = path[(k + 1) % N]
      a[4] = Math.hypot(b[0] - a[0], b[1] - a[1], b[2] - a[2]) / speed
    }
    return path.every(([x, y, z, yaw]) => clear(x, y, z, yaw)) ? path : null
  }
  for (const f of [0.5, 0.42, 0.58, 0.35, 0.66]) {
    const ax = 4.2 * f / 0.5, az = Math.max(3, 4.6 * f / 0.5)
    const home = loop(Math.max(3, ax), az, 12, 1.4)
    if (!home) continue
    // 늘 같은 타원만 돌면 정해진 동선으로 보였다(사용자 의견, 2026-12-17). 앞 가운데 점은 같고 폭, 둥실거림, 빠르기가 다른 타원을 더한다.
    // 다른 타원의 첫 점 높이는 집 높이와 조금 다를 수 있어, 첫 점 둘레 여섯 점에 걸쳐 집 높이로 맞춘다.
    const loops = [home]
    for (const [k, bob, speed] of [[0.8, 16, 1.1], [1.2, 8, 1.7], [0.65, 12, 1.25]]) {
      const alt = loop(Math.max(3, ax * k), az, bob, speed)
      if (!alt) continue
      const dy = home[0][1] - alt[0][1]
      if (Math.abs(dy) > 0.6) continue
      alt.forEach((p, i) => { p[1] += dy * Math.max(0, 1 - Math.min(i, N - i) / 6) })
      for (let i = 0; i < N; i++) {
        const a = alt[i], b = alt[(i + 1) % N]
        a[4] = Math.hypot(b[0] - a[0], b[1] - a[1], b[2] - a[2]) / speed
      }
      if (alt.every(([x, y, z, yaw]) => clear(x, y, z, yaw))) loops.push(alt)
    }
    return loops
  }
  throw new Error('물고기가 산호를 피해 돌 길이 없다')
}

// 앱과 같은 식으로 길을 따라가며 겹침을 검사한다. 새는 발밑보다 낮아지지 않는지도 본다.
function verify(path, kind, clear, under) {
  for (let i = 0; i < path.length; i++) for (let s = 0; s <= 10; s++) {
    const [x, y, z, yaw] = poseAt(path, i, s / 10, kind)
    if (!clear(x, y, z, yaw)) throw new Error(`${kind} 길 ${i}번째 ${s / 10}에서 다른 칸과 겹친다`)
    if (kind === 'hop' && under(x, y, z, yaw) > y + 0.05) throw new Error(`새가 ${i}번째 길에서 바닥을 파고든다`)
  }
}
