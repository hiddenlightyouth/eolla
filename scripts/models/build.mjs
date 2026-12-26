// 펫 모델 JSON을 만든다. 사용법: node scripts/models/build.mjs [출력 경로]
// 종족 파일(species/*.mjs)의 앉은 모델마다 걷기와 잠 자세를 더하고, 얼굴 마무리(face.mjs)를 붙인다.
// 새 종족은 species/에 파일을 더하고 아래 SPECIES에 넣는다.
import fs from 'node:fs'
import { leanZ } from './shapes.mjs'
import { walkPose, sleepPose } from './poses.mjs'
import { addEyelids, addTongue } from './face.mjs'
import { egg } from './species/egg.mjs'
import { lizard } from './species/lizard.mjs'
import { cat } from './species/cat.mjs'
import { dog } from './species/dog.mjs'
import { turtle } from './species/turtle.mjs'
import { seal } from './species/seal.mjs'
import { bird } from './species/bird.mjs'
import { seagull } from './species/seagull.mjs'

const SPECIES = [...egg, ...lizard, ...cat, ...dog, ...turtle, ...seal, ...bird, ...seagull]

// 모델에 담는 단계(stage)와 품종 털색(coat). 앱은 단계로 카메라 거리를, 털색으로 칠할 색을 정한다.
const extraOf = (sp) => ({ ...(sp.stage ? { stage: sp.stage } : {}), ...(sp.coat ? { coat: sp.coat } : {}), ...(sp.quirk ? { quirk: sp.quirk } : {}), ...(sp.gait ? { gait: sp.gait } : {}), ...(sp.sheds ? { sheds: true } : {}) })

const models = SPECIES.flatMap(sp => {
  const sit = sp.make(sp.o);
  const { b } = sit;
  const H = sp.o.head;
  const arm = { w: 2, ...(sp.o.arm ?? { x: 3, top: 10, z: 3, w: 1 }) };
  const lz = y => Math.round(leanZ(sp.o, y));
  const cellsOf = (b) => [...b.cells.values(), ...b.extras].map(c => ({
    p: [c.x, c.y, c.z], s: c.s, slot: c.slot, part: c.part ?? 'body', ...(c.rot ? { r: c.rot } : {})
  }));
  const model = {
    id: sp.id, name: sp.name, yaw: sp.yaw ?? 0.5, ...(sp.o.tone ? { tone: sp.o.tone } : {}), ...extraOf(sp),
    pivots: {
      body: [0, 0, 0], head: [0, H.y0, (H.z0 + H.z1) / 2 + lz(H.y0)],
      tail: [0, 1, -4], frill: [0, sp.o.frillY ?? 19, -3 + lz(sp.o.frillY ?? 19)],
      dewlap: [0, 14, 5 + lz(14)], beard: [0, 10.5, 3 + lz(10.5)],
      ...(sp.pivots ?? {}), ...(sp.o.pivots ?? {}),
      crack: [0,0,0], crack2: [0,0,0], peek: [0,0,0],
      armL: [-(arm.x + arm.w / 2), arm.top, arm.z + arm.w / 2 + lz(arm.top)],
      armR: [arm.x + arm.w / 2, arm.top, arm.z + arm.w / 2 + lz(arm.top)]
    },
    cells: cellsOf(b)
  };
  if (sp.id === 'egg') return [model];
  // 자기 자세를 직접 만드는 종족(바다거북: 쉬기, 헤엄, 잠). 공용 걷기와 잠 자세를 쓰지 않는다.
  if (sp.custom) {
    model.pivots = { ...sp.custom.pivots, crack: [0, 0, 0], crack2: [0, 0, 0], peek: [0, 0, 0] }
    // 등 위 친구의 길(buddy.mjs). 앉은 모델과 자세마다 따로 계산한다.
    if (sp.custom.buddy) model.buddy = sp.custom.buddy
    return [model, ...sp.custom.poses.map(p => ({ id: p.id, name: sp.name, yaw: p.yaw, ...extraOf(sp), pivots: p.pose.pivots, ...(p.pose.buddy ? { buddy: p.pose.buddy } : {}), cells: cellsOf(p.pose.b) }))]
  }
  // 걷기 자세(poses.mjs). 머리 장식의 축은 머리와 같은 만큼 옮긴다.
  const walk = walkPose(sp, sit);
  const moved = Object.fromEntries(['head', 'frill', 'dewlap', 'beard'].map(k => [k, walk.shift(model.pivots[k])]));
  // 잠 자세(poses.mjs). C자로 웅크리고 꼬리로 감싼다.
  const sleep = sleepPose(sp, sit);
  const slept = Object.fromEntries(['head', 'frill', 'dewlap', 'beard'].map(k => [k, sleep.shift(model.pivots[k])]));
  // 들림 자세: 걷기와 같은 부위로 몸통만 짧게 만든다. 앱이 세워서 매단다.
  const hold = walkPose(sp, sit, true)
  const held = Object.fromEntries(['head', 'frill', 'dewlap', 'beard'].map(k => [k, hold.shift(model.pivots[k])]))
  return [model, {
    id: sp.id + '-hold', name: sp.name, yaw: 1.15, ...(sp.o.tone ? { tone: sp.o.tone } : {}), ...extraOf(sp),
    pivots: { body: [0, 0, 0], ...held, tail: hold.tailPivot, ...hold.legPivots },
    cells: cellsOf(hold.b)
  }, {
    // 걷는 도마뱀은 0.85로 고양이와 강아지(1.15)보다 얼굴 쪽으로 더 돌려 둔다. 낮고 긴 몸에서 얼굴이 보이게 한 시안이다(2026-12-03, FB-16).
    id: sp.id + '-walk', name: sp.name, yaw: sp.o.paws ? 1.15 : 0.85, ...(sp.o.tone ? { tone: sp.o.tone } : {}), ...extraOf(sp),
    pivots: { body: [0, 0, 0], ...moved, tail: walk.tailPivot, ...walk.legPivots },
    cells: cellsOf(walk.b)
  }, {
    id: sp.id + '-sleep', name: sp.name, yaw: 0.5, ...(sp.o.tone ? { tone: sp.o.tone } : {}), ...extraOf(sp),
    pivots: { body: [0, 0, 0], ...slept, tail: sleep.tailPivot },
    cells: cellsOf(sleep.b)
  }];
})
models.forEach(addEyelids)
for (const m of models) if (m.id !== 'egg') m.pivots.cheek = m.pivots.head
models.forEach(addTongue)
// 검사: 앉은 모델의 볼 바깥 끝이 머리 옆선 안에 있어야 한다. 삐져나오면 비스듬히 볼 때 얼굴이 잘려 보인다.
for (const m of models.filter(m => !/-(walk|sleep|hold)$/.test(m.id))) {
  const cheeks = m.cells.filter(c => c.part === 'cheek')
  if (!cheeks.length) continue
  const y = cheeks[0].p[1]
  const edge = Math.max(...m.cells.filter(c => c.part === 'head' && Math.abs(c.p[1] - y) < 0.6).map(c => Math.abs(c.p[0]) + c.s[0] / 2))
  const cheek = Math.max(...cheeks.map(c => Math.abs(c.p[0]) + c.s[0] / 2))
  if (cheek > edge - 0.5) throw new Error(`${m.id}: 볼(${cheek})이 머리 옆선(${edge})에 너무 붙었다`)
}
// 검사: 잠 자세의 머리는 앉은 머리를 옮긴 것이라 품종 얼굴 무늬(주둥이 같은 밝은 칸)가 남아 있어야 한다.
// 머리의 밝은 칸을 모두 몸 색으로 칠해 모든 고양이와 강아지가 잘 때 단색이 된 적이 있다(EOLLA-34). 지금은 가장 적은 품종도 19%가 남는다.
// 주둥이 무늬가 있는 포유류(o.paws, 고양이와 강아지)만 본다. 도마뱀 머리의 밝은 칸은 턱 밑면뿐이라 잘 때 모두 몸 색이다.
for (const m of models.filter(m => m.id.endsWith('-sleep'))) {
  const sitId = m.id.slice(0, -'-sleep'.length)
  if (!SPECIES.find(s => s.id === sitId)?.o?.paws) continue
  const sit = models.find(s => s.id === sitId)
  const headBelly = (x) => x.cells.filter(c => c.part === 'head' && c.slot === 'belly').length
  if (sit && headBelly(sit) > 0 && headBelly(m) < headBelly(sit) * 0.15) throw new Error(`${m.id}: 잠 머리의 밝은 칸이 앉은 머리의 15%보다 적다(${headBelly(m)}/${headBelly(sit)})`)
}
// 검사: 고양이와 강아지의 들림 몸통은 세로(몸 길이, z)가 가로(폭, x)보다 길어야 한다. 앱이 세워서 매달면 z가 세로가 된다.
// 걷기 몸에 비율을 곱해 만들던 때 걷기를 다듬자 몸통이 가로로 더 길어져 짧고 통통해 보였다(FB-16).
for (const m of models.filter(m => m.id.endsWith('-hold'))) {
  if (!SPECIES.find(s => s.id === m.id.slice(0, -'-hold'.length))?.o?.paws) continue
  const body = m.cells.filter(c => c.part === 'body')
  const span = (k) => Math.max(...body.map(c => c.p[k] + c.s[k] / 2)) - Math.min(...body.map(c => c.p[k] - c.s[k] / 2))
  if (span(2) <= span(0)) throw new Error(`${m.id}: 들림 몸통 세로(${span(2)})가 가로(${span(0)})보다 길지 않다`)
}
// 검사: 고양이, 강아지, 도마뱀의 앉은 머리에서 귀, 귀 끝 털, 코가 떨어져 있지 않아야 한다. 푸들 귀와 아기 메인쿤 귀 끝 털이 떠 있던 적이 있다(EOLLA-354).
// 코를 빼고 검사하던 때는 강아지 다섯 품종의 코가 주둥이에서 반 칸 떨어진 것을 놓쳤다(EOLLA-380). 턱 아래 털끝은 앉은 몸통에 묻히므로 뺀다.
// 기울인 칸(독수리의 머리깃)은 그 칸을 감싸는 곧은 상자로 잰다. 기울이기 전 크기로 재면 이어진 깃도 떨어졌다고 나온다.
const turn = (v, r) => r.reduceRight((p, a, k) => {
  const [i, j] = [(k + 1) % 3, (k + 2) % 3], q = [...p]
  q[i] = p[i] * Math.cos(a) - p[j] * Math.sin(a)
  q[j] = p[i] * Math.sin(a) + p[j] * Math.cos(a)
  return q
}, v)
const spanOf = ({ s, r }) => r ? [0, 1, 2].map(d => [0, 1, 2].reduce((sum, k) => sum + Math.abs(turn([0, 1, 2].map(i => i === k ? s[k] : 0), r)[d]), 0)) : s
for (const m of models.filter(m => !/^(egg|turtle|seal)/.test(m.id) && !/-(walk|sleep|hold)$/.test(m.id))) {
  const chin = SPECIES.find(s => s.id === m.id).o.head.y0
  const head = m.cells.filter(c => c.part === 'head' && c.slot !== 'eye' && c.p[1] >= chin)
  const span = new Map(head.map(c => [c, spanOf(c)]))
  const joined = new Set([head[0]]), todo = [head[0]]
  while (todo.length) {
    const a = todo.pop()
    for (const c of head) if (!joined.has(c) && [0, 1, 2].every(d => Math.abs(a.p[d] - c.p[d]) <= (span.get(a)[d] + span.get(c)[d]) / 2 + 0.15)) { joined.add(c); todo.push(c) }
  }
  if (joined.size < head.length) throw new Error(`${m.id}: 머리에서 떨어진 칸이 ${head.length - joined.size}개 있다`)
}
// 검사: 웰시코기는 잘 때도 얼굴 앞면의 흰 볼이 앉았을 때와 같아야 한다(EOLLA-354).
for (const stage of ['baby', 'little', 'grown']) {
  const [sit, sleep] = ['', '-sleep'].map(p => models.find(m => m.id === `dog-${stage}-corgi${p}`))
  const cheeks = (m) => {
    const front = Math.max(...m.cells.filter(c => c.part === 'head' && c.slot === 'body').map(c => c.p[2]))
    return m.cells.filter(c => c.part === 'head' && c.slot === 'belly' && c.p[2] >= front).length
  }
  if (cheeks(sleep) !== cheeks(sit)) throw new Error(`${sleep.id}: 잘 때 흰 볼 칸(${cheeks(sleep)})이 앉았을 때(${cheeks(sit)})와 다르다`)
}
// 앱이 읽는 압축 형식(2026-11-25, EOLLA-43). 칸마다 위치, 크기, 부위, 슬롯 이름을 다 적으면 12MB가 넘었다.
// 모델마다 칸 종류(부위, 슬롯, 크기, 회전) 표 kinds를 두고, 같은 종류가 이어지는 칸을 묶음 하나([종류 번호, x, y, z, x, y, z, ...])로 적는다.
// 크기 [1, 1, 1]과 회전 없음은 생략한다. 칸 순서는 그대로라 앱이 만드는 꼭짓점도 예전과 바이트까지 같다. 앱은 VoxelModel.init(from:)에서 칸 목록으로 되살린다.
// id는 모델 객체 맨 앞에 둔다(VoxelModel.split이 조각 맨 앞의 id로 이름을 읽는다).
function compact(model) {
  const { cells, ...rest } = model
  const kinds = [], index = new Map(), runs = []
  let last = -1
  for (const c of cells) {
    const unit = c.s[0] === 1 && c.s[1] === 1 && c.s[2] === 1
    const kind = { part: c.part, slot: c.slot, ...(unit ? {} : { s: c.s }), ...(c.r ? { r: c.r } : {}) }
    const key = JSON.stringify(kind)
    let k = index.get(key)
    if (k === undefined) { k = kinds.length; index.set(key, k); kinds.push(kind) }
    if (k !== last) { runs.push([k]); last = k }
    runs[runs.length - 1].push(...c.p)
  }
  return { ...rest, kinds, runs }
}
const out = process.argv[2] ?? new URL('../../eolla/Resources/pet-models.json', import.meta.url)
fs.writeFileSync(out, JSON.stringify(models.map(compact)))
console.log(`${models.length}개 모델`)
