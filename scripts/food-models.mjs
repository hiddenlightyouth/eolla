import fs from 'node:fs';

// 먹이 블록 모델. 펫 모델과 같은 좌표 단위(블록 한 칸 = 1)이고, 색은 펫 색과 상관없는 음식 고유 색이다.
// 바닥이 y = 0, 가운데가 x = 0, z = 0이다. 실행: node scripts/food-models.mjs
// 크기는 아기 머리 정도(가로 4에서 6칸)로 맞춘다. 장면에서 펫 키에 맞춰 줄인다.
const C = {
  cricket: '8A5A2E', cricketDark: '6A4220', cricketLeg: '5A3818', cricketShine: 'B07A45', cricketHead: '3E2612', eye: '141414',
  dish: 'F1ECE4', dishShade: 'D9D1C4', puree: 'F59A23', pureeLight: 'FFC861', berry: 'E2475A',
  bowl: 'E4EAF1', bowlShade: 'B9C4D2', water: '4DB8F0', waterMid: '7FCFF7', waterLight: 'C8EEFF',
  fish: '8FA9C2', fishDark: '6E8AA6', fishBelly: 'E6EEF4', fin: '6E8AA6',
  bone: 'F4EBDC', boneShade: 'DCCDB4',
  pouch: 'F6F1E6', pouchStripe: 'E8738A', chicken: 'F2D3A0', chickenLight: 'FBE6C2',
  potatoSkin: '9A3F5C', potatoSkinDark: '7A2E47', potatoSkinLight: 'B5577A', potato: 'F7B740', potatoLight: 'FFD36B',
  shell: 'EBD5B3', shellStripe: 'D6B98F', shellEdge: 'BF9A6A', shellInside: 'FBEFE6', clam: 'F2B8A2',
  sponge: 'F29A38', spongeDark: 'D97A22', spongeHole: '8A4A14', rock: 'A7A39B', rockDark: '8C887F',
  jelly: 'F4B6D6', jellyLight: 'FAD7EA', jellyDark: 'E08FBC', tentacle: 'EFA3CB'
};

function model(id) {
  const cells = [];
  const put = (x, y, z, c, s = [1, 1, 1]) => cells.push({ p: [x, y, z], s, c: C[c] });
  const box = (xs, ys, zs, paint) => {
    for (let x = xs[0]; x <= xs[1]; x++) for (let y = ys[0]; y <= ys[1]; y++) for (let z = zs[0]; z <= zs[1]; z++) {
      const c = paint(x, y, z);
      if (c) put(x, y + 0.5, z, c);
    }
  };
  return { id, cells, put, box };
}

// 귀뚜라미: 마디가 보이는 길쭉한 몸, 진한 머리와 까만 눈, 접어 올린 큰 뒷다리, 등 뒤로 휘어 넘어가는 긴 더듬이.
function cricket() {
  const m = model('food-cricket');
  for (let z = -2; z <= 1; z++) for (const x of [-0.5, 0.5]) {
    m.put(x, 0.5, z, 'cricket');
    m.put(x, 1.5, z, z === -1 ? 'cricketDark' : z === 1 ? 'cricket' : 'cricketShine');
  }
  for (const x of [-0.5, 0.5]) m.put(x, 0.5, -3, 'cricketDark', [1, 1, 1]);
  m.put(0, 1.1, 2.3, 'cricketHead', [1.8, 1.6, 1.2]);
  for (const s of [-1, 1]) {
    m.put(s * 0.75, 1.5, 2.95, 'eye', [0.35, 0.4, 0.2]);
    // 뒷다리: 굵은 넓적다리가 등보다 높이 솟고, 가는 정강이가 바닥으로 내려온다.
    m.put(s * 1.25, 1.9, -1.2, 'cricketLeg', [0.5, 0.9, 2.2]);
    m.put(s * 1.25, 0.8, -2.4, 'cricketLeg', [0.35, 1.6, 0.35]);
    m.put(s * 1.2, 0.3, 0.8, 'cricketLeg', [0.35, 0.6, 0.35]);
    m.put(s * 1.2, 0.3, 1.7, 'cricketLeg', [0.35, 0.6, 0.35]);
    // 더듬이: 머리에서 위로 솟았다가 등 뒤로 길게 넘어간다.
    m.put(s * 0.45, 2.3, 2.8, 'cricketHead', [0.2, 0.9, 0.2]);
    m.put(s * 0.6, 2.85, 1.6, 'cricketHead', [0.2, 0.2, 2.4]);
    m.put(s * 0.8, 2.6, -0.2, 'cricketHead', [0.2, 0.2, 1.4]);
    m.put(s * 0.35, 0.9, -3.8, 'cricketHead', [0.2, 0.2, 0.8]);
  }
  return m;
}

// 과일 퓨레: 낮은 흰 접시에 주황 퓨레가 볼록하고, 위에 빨간 열매 한 알.
function fruit() {
  const m = model('food-fruit');
  m.box([-2, 2], [0, 0], [-2, 2], (x, y, z) => (Math.abs(x) === 2 && Math.abs(z) === 2 ? null : Math.abs(x) === 2 || Math.abs(z) === 2 ? 'dishShade' : 'dish'));
  m.box([-1, 1], [1, 1], [-1, 1], (x, y, z) => (x === -1 && z === -1 ? 'pureeLight' : 'puree'));
  m.put(0, 2.5, 0, 'pureeLight');
  m.put(0.5, 3.1, 0.5, 'berry', [0.8, 0.8, 0.8]);
  return m;
}


// 물: 낮고 둥근 그릇에 하늘색 물이 가득. 테두리를 낮게 두어 위에서 물이 잘 보인다.
function water() {
  const m = model('food-water');
  for (let x = -2; x <= 2; x++) for (let z = -2; z <= 2; z++) {
    if (Math.abs(x) === 2 && Math.abs(z) === 2) continue;
    m.put(x, 0.3, z, 'bowlShade', [1, 0.6, 1]);
    const edge = Math.abs(x) === 2 || Math.abs(z) === 2;
    if (edge) m.put(x, 0.85, z, 'bowl', [1, 0.5, 1]);
    else m.put(x, 0.85, z, x === -1 && z === -1 ? 'waterLight' : x + z === -1 ? 'waterMid' : 'water', [1, 0.56, 1]);
  }
  return m;
}

// 생선: 접시 위에 옆으로 누운 작은 물고기. 꼬리지느러미는 두 갈래, 배는 밝다(고양이 간식).
function fish() {
  const m = model('food-fish');
  m.box([-2, 2], [0, 0], [-2, 2], (x, y, z) => (Math.abs(x) === 2 && Math.abs(z) === 2 ? null : Math.abs(x) === 2 || Math.abs(z) === 2 ? 'dishShade' : 'dish'));
  for (let z = -1; z <= 2; z++) {
    m.put(0, 1.5, z, z === 2 ? 'fishDark' : 'fish', [1.6, 1, 1]);
    m.put(0, 1.15, z, 'fishBelly', [1.4, 0.3, 1]);
  }
  m.put(0.55, 1.75, 2, 'eye', [0.2, 0.3, 0.3]);
  m.put(-0.55, 1.75, 2, 'eye', [0.2, 0.3, 0.3]);
  for (const y of [1.1, 1.9]) m.put(0, y, -1.9, 'fin', [0.4, 0.6, 0.9]);
  m.put(0, 2.15, 0.5, 'fin', [0.3, 0.4, 1.2]);
  return m;
}

// 뼈 간식: 가운데 막대 양 끝에 둥근 마디가 둘씩(강아지 간식).
function bone() {
  const m = model('food-bone');
  m.put(0, 0.6, 0, 'bone', [1.1, 1.1, 3.2]);
  for (const z of [-1.9, 1.9]) for (const x of [-0.6, 0.6]) m.put(x, 0.65, z, x < 0 ? 'boneShade' : 'bone', [1.1, 1.2, 1.1]);
  return m;
}

// 닭고기 퓨레: 과일 퓨레와 같은 둥근 접시에 짜 놓은 연한 살색 퓨레가 둥글게 쌓이고, 끝이 살짝 말려 올라간다.
// 닭고기 퓨레: 과일 퓨레와 같은 둥근 접시에 연한 살색 퓨레를 둥글게 짜 놓고, 끝이 뾰족 올라간다.
// 접시 오른쪽에는 줄무늬 스틱 봉지가 누워 있다(고양이 간식).
function chickenPuree() {
  const m = model('food-chicken-puree');
  m.box([-2, 2], [0, 0], [-2, 2], (x, y, z) => (Math.abs(x) === 2 && Math.abs(z) === 2 ? null : Math.abs(x) === 2 || Math.abs(z) === 2 ? 'dishShade' : 'dish'));
  // 퓨레: 모서리를 깎은 3칸 덩이, 그 위 2칸, 맨 위 뾰족한 끝.
  m.put(-0.3, 1.3, 0, 'chicken', [3, 0.6, 2]);
  m.put(-0.3, 1.3, 0, 'chicken', [2, 0.6, 3]);
  m.put(-0.3, 1.85, 0, 'chicken', [1.8, 0.5, 1.8]);
  m.put(-0.6, 1.87, 0.4, 'chickenLight', [0.9, 0.52, 0.9]);
  m.put(-0.3, 2.3, 0, 'chickenLight', [0.8, 0.4, 0.8]);
  m.put(-0.2, 2.6, -0.1, 'chickenLight', [0.35, 0.3, 0.35]);
  // 봉지: 접시 오른쪽 바닥에 눕힌다. 뜯긴 끝은 앞쪽이다.
  for (let i = 0; i < 4; i++) m.put(3.1, 0.4, -1.8 + i * 0.9, i % 2 ? 'pouchStripe' : 'pouch', [0.9, 0.8, 0.9]);
  m.put(3.1, 0.35, 1.9, 'pouch', [0.6, 0.6, 0.5]);
  return m;
}

// 고구마: 가운데가 굵고 양 끝이 가늘어지는 자주색 고구마 하나와, 노란 속이 보이게 자른 반쪽(강아지 간식).
// 껍질은 위가 밝고 아래가 진하며, 자른 면 가운데가 더 밝다.
function sweetPotato() {
  const m = model('food-sweet-potato');
  for (let z = -2; z <= 2; z++) {
    const w = Math.abs(z) === 2 ? 0.7 : 1;
    m.put(-1, 0.5, z, z === 0 ? 'potatoSkinDark' : 'potatoSkin', [1.6 * w, 1 * w, 1]);
    if (Math.abs(z) < 2) m.put(-1, 1.25, z, z === 1 ? 'potatoSkinLight' : 'potatoSkin', [1.2 * w, 0.5, 1]);
  }
  m.put(-1, 0.5, 2.7, 'potatoSkinDark', [0.5, 0.5, 0.6]);
  m.put(-1, 0.45, -2.6, 'potatoSkinDark', [0.4, 0.4, 0.4]);
  m.put(1.6, 0.4, -0.2, 'potatoSkin', [1.6, 0.8, 2.2]);
  m.put(1.6, 0.85, -0.2, 'potato', [1.3, 0.2, 1.9]);
  m.put(1.6, 0.97, -0.2, 'potatoLight', [0.7, 0.06, 1.1]);
  return m;
}

// 조개: 둥근 부채꼴 껍데기. 큰 것은 경첩(뒤)이 붙어 있고 앞만 벌어져 분홍 속살이 보이며, 작은 것은 닫혀 있다.
// 조개: 둥근 부채꼴 껍데기. 큰 것은 경첩(뒤)이 붙어 있고 앞만 벌어져 분홍 속살이 보이며, 작은 것은 닫혀 있다.
// 조개: 둥근 부채꼴 껍데기. 큰 것은 경첩(뒤)이 붙어 있고 앞만 벌어져 분홍 속살이 보이며, 작은 것은 닫혀 있다.
// 위 껍데기는 가운데가 볼록하고 둘레로 갈수록 둥글게 낮아지며, 경첩에서 퍼지는 줄무늬가 은은하게 번갈아 있다(물범 간식).
function clam() {
  const m = model('food-clam');
  const rows = [[3, 2], [5, 1], [5, 0], [3, -1], [1, -2]];
  const fan = (cx, cz, y, h, k, top) => {
    for (const [w, z] of rows) for (let i = 0; i < w; i++) {
      const col = i + (5 - w) / 2;
      const dist = Math.hypot(col - 2, z - 0.4);
      const hh = top ? h * Math.max(0.35, 1 - dist * 0.22) : h;
      m.put(cx + (col - 2) * k, y + hh / 2, cz + z * k, top ? (col % 2 ? 'shellStripe' : 'shell') : 'shellEdge', [k, hh, k]);
    }
  };
  fan(-0.6, 0, 0, 0.6, 0.85, false);
  m.put(-0.6, 0.8, 1.0, 'clam', [3.4, 0.4, 2]);
  m.put(-0.6, 0.8, -0.9, 'shellEdge', [1.6, 0.4, 1.6]);
  fan(-0.6, 0, 1.0, 1.0, 0.85, true);
  fan(2.4, -1.4, 0, 1.0, 0.5, true);
  return m;
}

// 해면: 낮은 바위 위에 주황 대롱 셋이 높이가 다르게 솟고, 끝에 진한 구멍이 뚫려 있다(거북 간식).
function sponge() {
  const m = model('food-sponge');
  m.box([-2, 2], [0, 0], [-1, 1], (x, y, z) => (Math.abs(x) === 2 && Math.abs(z) === 1 ? null : (x + z) % 2 ? 'rockDark' : 'rock'));
  for (const [x, z, h] of [[-1, 0, 3], [0.6, -0.4, 4], [1.6, 0.6, 2]]) {
    for (let y = 1; y < h; y++) m.put(x, y + 0.5, z, y % 2 ? 'sponge' : 'spongeDark', [1.2, 1, 1.2]);
    m.put(x, h + 0.25, z, 'sponge', [1.2, 0.5, 1.2]);
    m.put(x, h + 0.52, z, 'spongeHole', [0.6, 0.06, 0.6]);
  }
  return m;
}

// 해파리: 둥근 분홍 갓이 떠 있고, 갓 아래로 굽이진 촉수가 바닥까지 늘어진다(거북 간식).
// 해파리: 둥근 분홍 갓이 떠 있고, 갓 아래로 굽이진 촉수가 바닥까지 늘어진다(거북 간식).
// 갓은 넓은 테두리 위에 모서리를 깎은 몸을 얹어 반구처럼 보이게 하고, 왼쪽 위에 밝은 빛을 둔다.
function jellyfish() {
  const m = model('food-jellyfish');
  for (const [x, z, d] of [[-1.2, 0.9, 1], [0, 1.2, -1], [1.2, 0.9, 1], [-0.9, -0.7, -1], [0.9, -0.7, 1]]) {
    m.put(x, 1.75, z, 'tentacle', [0.35, 0.7, 0.35]);
    m.put(x + d * 0.25, 1.1, z, 'jellyDark', [0.35, 0.7, 0.35]);
    m.put(x, 0.45, z, 'tentacle', [0.35, 0.7, 0.35]);
    m.put(x - d * 0.2, 0.08, z, 'jellyDark', [0.5, 0.16, 0.35]);
  }
  m.put(0, 2.3, 0, 'jellyDark', [5, 0.5, 3]);
  m.put(0, 2.3, 0, 'jellyDark', [3, 0.5, 5]);
  m.put(0, 3.0, 0, 'jelly', [4, 0.9, 3]);
  m.put(0, 3.0, 0, 'jelly', [3, 0.9, 4]);
  m.put(0, 3.7, 0, 'jelly', [2, 0.5, 2]);
  m.put(-0.9, 3.25, 0.9, 'jellyLight', [0.9, 0.45, 0.9]);
  m.put(-0.4, 3.97, 0.4, 'jellyLight', [0.8, 0.06, 0.8]);
  return m;
}

const models = [cricket(), fruit(), water(), fish(), bone(), chickenPuree(), sweetPotato(), clam(), sponge(), jellyfish()].map(({ id, cells }) => ({ id, cells }));
fs.writeFileSync(process.argv[2] ?? 'eolla/Resources/food-models.json', JSON.stringify(models));
console.log(`Generated ${models.length} food models`);
