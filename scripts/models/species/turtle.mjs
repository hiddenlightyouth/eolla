// 바다거북 종족(대모거북). 사용자 개인 캐릭터라 일반 분양, 문 앞 알, 도감, 상점에는 나오지 않는다(turtle.family.json의 hidden). 디버그 창 관리자 칸에서만 고른다.
// 물에 사는 동물답게 쉴 때는 바닥에 엎드리고, 이동할 때는 바닥에서 떠올라 지느러미를 저으며 헤엄친다(앱 PetScene의 swim 걸음).
// 머리, 목, 얼굴, 구멍, 자세는 공용 몸(../seaTurtle.mjs)이 만든다. 종은 등딱지 윤곽과 높이, 등딱지 위 꾸밈, 지느러미 모양, 헤엄칠 때 펼치는 정도만 정한다.
// 색 역할(공용 몸 외): 대모 무늬 streak, 이끼 moss와 moss2(어른만, 오래 산 표시).
import { seaTurtleModels } from '../seaTurtle.mjs'

const HAWKSBILL = {
  id: 'hawksbill', name: '대모거북',
  // 아기는 머리가 등딱지만큼 크고 등딱지는 작고 동그란 무늬 없는 돔, 꼬마는 등딱지가 길어지며 무늬가 생기고, 어른은 등딱지가 머리보다 확실히 크고 뒤 가장자리가 톱니(대모거북 어른 표시)다.
  // 아기 등딱지는 뒤로 좁아지지 않는 동그란 돔이고(taper 0), 꼬마와 어른은 뒤로 좁아지는 눈물 모양이다.
  stages: {
    baby: { S: { rx: 4, rz: 4, h: 2.8, taper: 0 }, front: [4.2, 0.4, 1.6], back: [2.8, 0.75, 1.4], scutes: 'line' },
    little: { S: { rx: 5.5, rz: 6.5, h: 4.5, taper: 2.2 }, front: [5.6, 0.42, 1.9], back: [3.2, 0.8, 1.5], scutes: 'few', tiles: true },
    grown: { S: { rx: 7.5, rz: 8.5, h: 5.6, taper: 2.2 }, front: [7.6, 0.45, 2.2], back: [3.9, 0.85, 1.7], scutes: 'all', tiles: true, moss: true, serrate: true },
  },
  // 노 모양 지느러미: 가운데가 넓고 끝이 가늘다. 짧게 뒤로 눕힌다(어른 앞 7.6칸).
  finWidth: (t) => Math.pow(Math.sin(Math.PI * Math.min(1, t * 1.15 + 0.08)), 0.7),
  swim: [1.15, 0.12],
  // 등딱지 판: 어른은 가운데 판 다섯, 양옆 판 넷씩, 가장자리 판. 꼬마는 가운데 셋, 양옆 둘. 아기는 가운데 줄만.
  shell: (D, { S, stage, widthAt, inShell, tops }) => {
    const nv = D.scutes === 'all' ? 5 : 3, nc = D.scutes === 'all' ? 4 : 2
    const scuteOf = (x, z) => {
      const u = x / (widthAt(z) + 0.5), v = (z + S.rz) / (2 * S.rz + 1)
      if (D.scutes !== 'line' && Math.hypot(u, z / (S.rz + 0.5)) > 0.86) return 'm' + Math.floor((Math.atan2(z, x) + Math.PI) / (Math.PI / 7))
      if (Math.abs(u) < 0.26) return 'v' + Math.min(nv - 1, Math.floor(v * nv))
      return 'c' + Math.sign(u) + Math.min(nc - 1, Math.floor(v * nc))
    }
    const border = (x, z) => D.scutes === 'line' ? Math.abs(x) === 1 && Math.abs(z) < S.rz - 1 : [[1, 0], [0, 1]].some(([dx, dz]) => inShell(x + dx, z + dz) && scuteOf(x + dx, z + dz) !== scuteOf(x, z))
    return {
      // 기와 판(대모거북의 표시): 판마다 뒤쪽 절반을 들어(어른 한 칸, 꼬마 반 칸), 앞 판의 뒤 끝이 뒤 판 위에 기와처럼 얹혀 보이게 한다.
      // 옆에서 보면 등선이 뒤로 향한 톱니가 되고, 머리와 지느러미를 숨기고 자는 모습에서도 대모거북으로 읽힌다(사용자 결정, 2026-12-14).
      // 판 경계는 가운데 판과 옆 판에만 긋는다. 기와 끝(판의 뒤 가장자리)은 밝은 테 색으로 칠해 들린 끝이 빛을 받은 것처럼 보이게 한다. 그 뒤의 판 경계는 진한 그늘이다.
      surface: (x, z) => {
        const sid = D.tiles ? scuteOf(x, z) : '', n = sid[0] === 'v' ? nv : sid[0] === 'c' ? nc : 0
        const vz = (z + S.rz) / (2 * S.rz + 1) * n, tile = n && vz - Math.floor(vz) < 0.5 ? (stage === 'grown' ? 1 : 0.5) : 0
        const lip = tile && inShell(x, z - 1) && scuteOf(x, z - 1) !== sid
        return { lift: tile, paint: lip ? 'rim' : border(x, z) ? 'stripe' : 'carapace' }
      },
      decorate: (b) => {
        // 어른 표시: 등딱지 뒤 가장자리가 톱니 모양(실제 대모거북). 뒤쪽 테에 한 칸 건너 작은 뾰족 끝을 단다.
        if (D.serrate) for (const [k] of tops) {
          const [x, z] = k.split(',').map(Number)
          if (z > -2 || inShell(x, z - 1) || ((x % 2) + 2) % 2 !== 0) continue
          b.half(x, S.y0 + 0.25, z - 0.6, [0.9, 0.5, 0.7], 'rim', 'body')
        }
        // 이끼(어른): 등 뒤쪽에 작은 이끼 다발 셋만 둔다(많으면 지저분해 보였다). 몇 군데는 짧은 이끼 털. 오래 산 거북이 표시(사용자 요청, 2026-11-14).
        if (D.moss) {
          const centers = [[-2, -4], [2, -5], [0, -2]]
          for (const [k, top] of tops) {
            const [x, z] = k.split(',').map(Number)
            const near = Math.min(...centers.map(([cx, cz]) => Math.hypot(x - cx, z - cz)))
            const size = ((x * 7 + z * 13) % 5 + 5) % 5
            if (near >= 1.1 + size * 0.1) continue
            b.half(x, top + 0.6, z, [1, 0.2, 1], (x + z) % 3 === 0 ? 'moss2' : 'moss', 'body')
            if (near < 0.8 && (x + 2 * z) % 3 === 0) b.half(x + 0.15, top + 0.95, z - 0.1, [0.4, 0.5, 0.4], 'moss2', 'body')
          }
        }
      },
    }
  },
}

// 등딱지 판 나누기: 가운데 판 nv개, 양옆 판 nc개씩. 판마다 중심과 크기를 미리 구해 둔다(판 안의 나이테, 밝은 가운데).
function scuteMap(S, widthAt, inShell, nv, nc) {
  const id = (x, z) => {
    const u = x / (widthAt(z) + 0.5), v = (z + S.rz) / (2 * S.rz + 1)
    return Math.abs(u) < 0.3 ? 'v' + Math.min(nv - 1, Math.floor(v * nv)) : 'c' + Math.sign(u) + Math.min(nc - 1, Math.floor(v * nc))
  }
  const acc = new Map()
  for (let x = -Math.ceil(S.rx); x <= Math.ceil(S.rx); x++) for (let z = -Math.ceil(S.rz); z <= Math.ceil(S.rz); z++) {
    if (!inShell(x, z)) continue
    const k = id(x, z), a = acc.get(k) ?? { n: 0, x: 0, z: 0, pts: [] }
    a.n++; a.x += x; a.z += z; a.pts.push([x, z]); acc.set(k, a)
  }
  for (const a of acc.values()) { a.x /= a.n; a.z /= a.n; a.r = Math.max(1, ...a.pts.map(([x, z]) => Math.hypot(x - a.x, z - a.z))) }
  const border = (x, z) => [[1, 0], [0, 1]].some(([dx, dz]) => inShell(x + dx, z + dz) && id(x + dx, z + dz) !== id(x, z))
  return { id, border, at: (x, z) => { const a = acc.get(id(x, z)); return Math.hypot(x - a.x, z - a.z) / a.r } }
}

// 육지거북(무료, 설카타육지거북이 모델이다). 등딱지 높이와 돔 모양은 숲 정원 거북과 같다. 더 높게 솟으면 빵처럼 부자연스러웠다(사용자 의견, 2026-12-16). 높게 솟은 돔 등딱지와 코끼리처럼 굵은 다리. 판은 크게 두고 가운데만 밝다. 판 가운데를 한 단 올리면 등이 계단처럼 지저분했다.
// 어른은 판마다 나이테 한 줄과 앞다리 큰 비늘이 생긴다. 등딱지 가장자리는 몸 색 그대로 둔다(밝은 테는 다리 옆에서 조각처럼 보였다).
// 뒷다리 가시 비늘도 조각처럼 보여 뺐다(2026-12-16 점검). 버릇은 머리를 등딱지에 쏙 넣었다 빼꼼.
const TORTOISE = {
  id: 'tortoise', name: '육지거북', quirk: null, land: true, dome: [2.4, 0.7], edge: 'carapace',
  stages: {
    baby: { S: { rx: 4, rz: 4.5, h: 3.6, taper: 0 }, lift: 1, leg: 2, nv: 3, nc: 2 },
    little: { S: { rx: 5.5, rz: 6, h: 5, taper: 0 }, lift: 1, leg: 2, nv: 3, nc: 2 },
    grown: { S: { rx: 7, rz: 7.5, h: 6.2, taper: 0 }, lift: 2, leg: 3, nv: 4, nc: 3, rings: true, scales: true },
  },
  shell: (D, { S, widthAt, inShell }) => {
    const M = scuteMap(S, widthAt, inShell, D.nv, D.nc)
    return {
      surface: (x, z) => {
        const t = M.at(x, z)
        if (M.border(x, z)) return { lift: 0, paint: 'stripe' }
        return { lift: 0, paint: t < 0.28 ? 'rim' : D.rings && t > 0.55 && t < 0.7 ? 'streak' : 'carapace' }
      },
      decorate: () => {},
    }
  },
}

// 숲 정원 거북(유료, 육지, 현실에 없는 거북). 산호 정원 거북의 육지 짝이다. 나무껍질 색 등딱지 위를 이끼가 덮고 숲이 자란다.
// 아기는 세 잎 새싹 하나, 꼬마는 어린나무와 버섯, 어른은 둥근 나무 한 그루, 버섯, 노란 꽃. 자란 보람이 눈에 보이게 한다.
// 머리 위 새싹, 초록 몸에 노란 턱은 다른 작품 캐릭터를 떠올리게 해서 쓰지 않는다. 숲은 등딱지 위에만 자란다(2026-12-16).
// 어른은 작은 새 한 마리가 숲을 돌아다닌다(buddy 부위, 산호 정원 거북의 물고기와 같은 틀). 버릇은 몸을 흔들어 나뭇잎 살랑.
const FOREST_GARDEN = {
  baby: [['sprout', 0, -1]],
  little: [['sapling', -1, -1], ['shroom', 2, 1]],
  grown: [['tree', -1, -1], ['shroom', 3, 1], ['flower', 2, -3], ['flower', -3, 2]],
}
const FOREST = {
  id: 'forest', name: '숲 정원 거북', quirk: 'rustle', land: true, buddy: 'hop', dome: [2.4, 0.7],
  stages: {
    baby: { S: { rx: 4, rz: 4.5, h: 3.6, taper: 0 }, lift: 1, leg: 2 },
    little: { S: { rx: 5.5, rz: 6, h: 5, taper: 0 }, lift: 1, leg: 2 },
    grown: { S: { rx: 7, rz: 7.5, h: 6.2, taper: 0 }, lift: 2, leg: 3 },
  },
  shell: (D, { S, stage, widthAt, tops }) => ({
    // 이끼 덮개: 등딱지 윗부분을 이끼가 덮고, 경계는 칸마다 조금씩 들쭉날쭉해 자연스럽다.
    surface: (x, z) => {
      const d = Math.hypot(x / (widthAt(z) + 0.5), z / (S.rz + 0.5)), wob = (((x * 7 + z * 13) % 3) + 3) % 3 * 0.05
      return { lift: 0, paint: d < 0.6 + wob ? 'moss' : 'carapace' }
    },
    decorate: (b) => {
      const topAt = (x, z) => tops.get(`${x},${z}`) ?? 4
      for (const [kind, x, z] of FOREST_GARDEN[stage]) {
        const y = topAt(x, z) + 0.5
        if (kind === 'sprout') {
          b.half(x, y + 0.4, z, [0.3, 0.8, 0.3], 'moss2', 'body')
          for (const [dx, dz] of [[-0.35, 0], [0.35, 0], [0, -0.35]]) b.half(x + dx, y + 0.95, z + dz, [0.5, 0.25, 0.5], 'moss2', 'body')
        } else if (kind === 'sapling' || kind === 'tree') {
          // 나무: 갈색 줄기 위에 둥근 잎 뭉치. 어른 나무는 잎 뭉치가 두 층이다.
          // 윗층은 leaf 색이라 겨울에는 눈이 얹힌다. 겨울은 moss가 눈이라 새싹과 꽃 줄기는 moss2(풀빛)로 칠한다.
          const big = kind === 'tree', th = big ? 2.8 : 1.6
          b.half(x, y + th / 2, z, [big ? 0.9 : 0.6, th, big ? 0.9 : 0.6], 'streak', 'body')
          const cy = y + th + 0.6
          b.half(x, cy, z, [big ? 4.4 : 2.2, big ? 1.8 : 1.2, big ? 4.4 : 2.2], 'moss2', 'body')
          b.half(x, cy + (big ? 1.4 : 0.9), z, [big ? 3 : 1.4, big ? 1.2 : 0.8, big ? 3 : 1.4], 'leaf', 'body')
          if (big) { b.half(x - 1.6, cy - 0.4, z + 1, [1.8, 1.3, 1.8], 'moss', 'body'); b.half(x + 1.7, cy + 0.1, z - 0.8, [1.6, 1.2, 1.6], 'moss', 'body') }
        } else if (kind === 'shroom') {
          b.half(x, y + 0.5, z, [0.7, 1, 0.7], 'belly', 'body')
          b.half(x, y + 1.2, z, [1.7, 0.6, 1.7], 'coral', 'body')
          b.half(x, y + 1.6, z, [1, 0.3, 1], 'coral', 'body')
          b.half(x + 0.4, y + 1.52, z + 0.5, [0.3, 0.06, 0.3], 'belly', 'body')
        } else {
          b.half(x, y + 0.5, z, [0.25, 1, 0.25], 'moss2', 'body')
          b.half(x, y + 1.1, z, [1, 0.3, 1], 'coral2', 'body')
          b.half(x, y + 1.2, z, [0.35, 0.2, 0.35], 'streak', 'body')
        }
      }
    },
  }),
  // 작은 새: 등딱지 오른쪽 앞에 앉은 동그란 새. 갈색 몸, 크림 가슴, 진한 날개, 짧은 꽁지, 작은 부리. 얼굴은 화면 쪽을 본다.
  extra: (b, { S, D, stage, tops, hidden }) => {
    if (stage !== 'grown' || hidden) return
    const x = 3, z = 2, y = (tops.get(`${x},${z}`) ?? S.y0 + 4) + 1.1
    b.half(x, y, z, [1.3, 1.1, 1.3], 'fish', 'buddy')
    b.half(x, y + 0.85, z + 0.15, [0.95, 0.85, 0.95], 'fish', 'buddy')
    b.half(x, y - 0.05, z + 0.62, [0.8, 0.7, 0.1], 'belly', 'buddy')
    for (const sx of [-1, 1]) b.half(x + sx * 0.68, y + 0.05, z - 0.1, [0.1, 0.7, 0.9], 'stripe', 'buddy')
    b.half(x, y + 0.3, z - 0.85, [0.6, 0.25, 0.6], 'stripe', 'buddy')
    b.half(x, y + 0.75, z + 0.68, [0.22, 0.18, 0.18], 'coral2', 'buddy')
    for (const sx of [-1, 1]) b.half(x + sx * 0.25, y + 1.0, z + 0.63, [0.14, 0.14, 0.05], 'eye', 'buddy')
  },
  extraPivots: (S) => ({ buddy: [0, S.y0 + S.h, 0] }),
}

// 산호 정원 거북(유료, 바다, 현실에 없는 거북). 대모거북과 같은 바다 몸에 매끈한 청록 등딱지, 그 위에 산호 정원이 자란다.
// 아기는 분홍 산호 싹 하나, 꼬마는 산호 둘, 어른은 산호 넷과 등 위를 맴도는 작은 물고기 한 마리(buddy 부위). 버릇은 물고기가 등 위를 한 바퀴 돌기.
const GARDEN = {
  baby: [['branch', 0, -1, 2]],
  little: [['branch', -1, -1, 3], ['brain', 2, 1]],
  grown: [['branch', -2, -2, 4], ['brain', 2, 0], ['anemone', -1, 3], ['branch', 3, -4, 2]],
}
// 산호 정원 거북 등 얼룩의 자리(등딱지 반지름에 대한 비율 u, v와 칸 단위 반지름 r)와 진한 점 자리. 어른일수록 많다.
const DAPPLES = {
  baby: [[-0.35, 0.3, 0.8], [0.4, -0.15, 0.7], [-0.1, -0.5, 0.6]],
  little: [[-0.4, 0.35, 1.1], [0.35, 0.45, 0.8], [0.45, -0.25, 1], [-0.3, -0.35, 0.9], [0.05, -0.65, 0.7]],
  grown: [[-0.45, 0.4, 1.3], [0.3, 0.55, 1], [0.5, -0.1, 1.2], [-0.2, -0.3, 1.1], [0.1, -0.65, 0.9], [-0.6, -0.05, 0.8], [0.05, 0.15, 0.7]],
}
const FRECKLES = {
  baby: [[0.25, 0.4], [-0.45, -0.2]],
  little: [[0, 0.1], [-0.55, 0], [0.55, 0.15], [0.2, -0.5]],
  grown: [[-0.1, 0.45], [0.55, 0.3], [-0.45, -0.55], [0.35, -0.45], [-0.3, 0.05], [0.2, -0.25]],
}

const CORAL = {
  id: 'coral', name: '산호 정원 거북', quirk: 'fish', buddy: 'swim',
  stages: {
    baby: { S: { rx: 4, rz: 4, h: 2.8, taper: 0 }, front: [4.2, 0.4, 1.6], back: [2.8, 0.75, 1.4] },
    little: { S: { rx: 5.5, rz: 6.5, h: 4.2, taper: 2.2 }, front: [5.6, 0.42, 1.9], back: [3.2, 0.8, 1.5] },
    grown: { S: { rx: 7.5, rz: 8.5, h: 5.2, taper: 2.2 }, front: [7.6, 0.45, 2.2], back: [3.9, 0.85, 1.7], fish: true },
  },
  finWidth: HAWKSBILL.finWidth,
  swim: [1.15, 0.12],
  shell: (D, { S, stage, tops }) => ({
    // 등 무늬: 물속으로 들어온 햇빛이 일렁이는 것처럼 밝은 얼룩(mark)이 둥글게 흩어지고, 사이사이 진한 점(stripe)이 하나씩 찍힌다.
    // 대모거북의 판 무늬(칸마다 솟은 판과 테두리)와 겹치지 않게 판 모양 없이 둥근 얼룩으로 한다(EOLLA-342, 사용자 의견 2026-12-18).
    surface: (x, z) => {
      const u = x / S.rx, v = z / S.rz
      if (DAPPLES[stage].some(([cu, cv, r]) => Math.hypot((u - cu) * S.rx, (v - cv) * S.rz) <= r)) return { lift: 0, paint: 'mark' }
      if (FRECKLES[stage].some(([cu, cv]) => Math.round(cu * S.rx) === x && Math.round(cv * S.rz) === z)) return { lift: 0, paint: 'stripe' }
      return { lift: 0, paint: 'carapace' }
    },
    decorate: (b) => {
      const topAt = (x, z) => tops.get(`${x},${z}`) ?? 4
      for (const [kind, x, z, n] of GARDEN[stage]) {
        const y = topAt(x, z) + 0.5
        if (kind === 'branch') {
          // 가지 산호: 반 칸 줄기가 올라가며 양옆으로 갈라진다. 끝은 밝게.
          for (let i = 0; i < n + 1; i++) b.half(x, y + 0.35 + i * 0.7, z, [0.75, 0.7, 0.75], 'coral', 'body')
          if (n >= 2) for (const s of [-1, 1]) for (let i = 0; i < n - 1; i++) b.half(x + s * (0.6 + i * 0.35), y + 1.05 + (i + 1) * 0.6, z + (s < 0 ? -0.1 : 0.2), [0.6, 0.6, 0.6], 'coral', 'body')
        } else if (kind === 'brain') {
          // 뇌 산호: 노란 낮은 돔 2x2에 진한 홈 한 줄.
          b.half(x + 0.5, y + 0.4, z + 0.5, [2.4, 0.8, 2.4], 'coral2', 'body')
          b.half(x + 0.5, y + 1.1, z + 0.5, [1.6, 0.6, 1.6], 'coral2', 'body')
          b.half(x + 0.5, y + 1.42, z + 0.5, [1.65, 0.06, 0.3], 'stripe', 'body')
        } else {
          // 말미잘: 보라 촉수 다섯이 위로, 끝은 분홍.
          for (const [dx, dz, h] of [[0, 0, 2], [-0.6, 0, 1.4], [0.6, 0, 1.4], [0, -0.6, 1.6], [0, 0.6, 1.5]]) {
            b.half(x + dx, y + h / 2, z + dz, [0.5, h, 0.5], 'coral3', 'body')
            b.half(x + dx, y + h + 0.15, z + dz, [0.6, 0.35, 0.6], 'coral', 'body')
          }
        }
      }
    },
  }),
  // 물고기: 등 위 오른쪽 앞에 떠 있는 작은 주황 물고기(친구 부위 buddy). 앱은 이 부위를 등 가운데 축 둘레로 늘 돌린다(버릇과 상관없이).
  extra: (b, { S, D, hidden }) => {
    if (!D.fish || hidden) return
    // 상자 하나에 꼬리 판 하나였던 모양은 물고기로 읽히지 않았고, 눈이 한쪽에만 있어 돌아 나가면 눈이 없었다(사용자 의견, 2026-12-17).
    // 주둥이 쪽이 좁아지는 몸, 등지느러미, 둘로 갈라진 꼬리, 양쪽 눈(크림 흰자에 검은 눈동자)으로 바꿨다.
    const x = 4, y = S.y0 + S.h + 2.5, z = 1
    b.half(x, y, z, [1.8, 1.3, 0.9], 'fish', 'buddy')
    b.half(x + 1.05, y - 0.05, z, [0.4, 0.9, 0.7], 'fish', 'buddy')
    b.half(x - 0.25, y, z, [0.3, 1.32, 0.94], 'belly', 'buddy')
    b.half(x - 0.1, y + 0.8, z, [0.9, 0.35, 0.2], 'fish', 'buddy')
    b.half(x - 1.1, y, z, [0.4, 0.6, 0.45], 'fish', 'buddy')
    for (const sy of [-1, 1]) b.half(x - 1.45, y + sy * 0.38, z, [0.35, 0.6, 0.2], 'fish', 'buddy')
    for (const sz of [-1, 1]) {
      b.half(x + 0.6, y + 0.15, z + sz * 0.47, [0.42, 0.42, 0.06], 'belly', 'buddy')
      b.half(x + 0.66, y + 0.15, z + sz * 0.5, [0.24, 0.26, 0.06], 'eye', 'buddy')
    }
  },
  extraPivots: (S) => ({ buddy: [0, S.y0 + S.h + 2.5, 0] }),
}

export const turtle = seaTurtleModels([HAWKSBILL, TORTOISE, FOREST, CORAL])
