import fs from 'node:fs';
import vm from 'node:vm';

// 사용자가 제공한 단계별 시안에서 블록 좌표와 부위 축을 추출한다.
const source = fs.readFileSync(process.argv[2] ?? new URL('./pet-model-definitions.js', import.meta.url), 'utf8');
const start = source.indexOf('function builder()');
const marker = source.indexOf('const R = new THREE.WebGLRenderer');
const end = marker < 0 ? source.length : marker;
if (start < 0 || end < start) throw new Error('지원하는 단계별 시안 형식이 아닙니다.');
const extract = `
SPECIES.map(sp => {
  const { b } = (sp.make ?? adultSit)(sp.o);
  const H = sp.o.head;
  const arm = sp.o.arm ?? { x: 3, top: 10, z: 3, w: 1 };
  const lz = y => Math.round(leanZ(sp.o, y));
  return {
    id: sp.id, name: sp.name, yaw: sp.yaw ?? 0.5,
    pivots: {
      body: [0, 0, 0], head: [0, H.y0, (H.z0 + H.z1) / 2 + lz(H.y0)],
      tail: [0, 1, -4], frill: [0, sp.o.frillY ?? 19, -3 + lz(sp.o.frillY ?? 19)],
      dewlap: [0, 14, 5 + lz(14)], beard: [0, 10.5, 3 + lz(10.5)],
      mouth: [0, H.y0, H.z1 + lz(H.y0)], ...(sp.pivots ?? {}),
      crack: [0,0,0], crack2: [0,0,0], peek: [0,0,0],
      armL: [-(arm.x + arm.w / 2), arm.top, arm.z + arm.w / 2 + lz(arm.top)],
      armR: [arm.x + arm.w / 2, arm.top, arm.z + arm.w / 2 + lz(arm.top)]
    },
    cells: [...b.cells.values(), ...b.extras].map(c => ({
      p: [c.x, c.y, c.z], s: c.s, slot: c.slot, part: c.part ?? 'body', ...(c.rot ? { r: c.rot } : {})
    }))
  };
})`;
const models = vm.runInNewContext(source.slice(start, end) + '\n' + extract, {}, { timeout: 10000 });
fs.writeFileSync(process.argv[3] ?? 'eolla/Resources/pet-models.json', JSON.stringify(models));
console.log(`Imported ${models.length} models`);
