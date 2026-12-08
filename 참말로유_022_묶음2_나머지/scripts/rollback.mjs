// 특정 번호 단계로 되돌리기.  사용법:  node scripts/rollback.mjs 003
// 안전장치: 되돌리기 전 현재 상태를 자동으로 새 번호로 저장하고,
//           되돌린 결과도 새 번호로 저장합니다. (그래서 "되돌리기를 되돌리기"도 가능)
import { execFileSync } from 'node:child_process';

const git = (...args) => execFileSync('git', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();

const raw = process.argv[2];
if (!raw || !/^\d{1,3}$/.test(raw)) {
  console.log('사용법: node scripts/rollback.mjs 003   (되돌릴 번호를 적어주세요)');
  console.log('번호 목록 보기: node scripts/versions.mjs');
  process.exit(1);
}
const n = raw.padStart(3, '0');

try {
  git('rev-parse', '--verify', `v${n}`);
} catch {
  console.log(`❌ ${n} 번 저장본을 찾을 수 없어요. node scripts/versions.mjs 로 번호를 확인해 주세요.`);
  process.exit(1);
}

// 1) 지금 상태 자동 저장
execFileSync('node', ['scripts/snapshot.mjs', `롤백전_자동저장(${n}으로_되돌리기_직전)`], { stdio: 'inherit' });

// 2) 선택한 번호의 모습으로 파일 전체를 되돌림 (그 뒤에 만든 파일도 정리)
git('read-tree', '-u', '--reset', `v${n}`);

// 3) 되돌린 결과도 새 번호로 저장
execFileSync('node', ['scripts/snapshot.mjs', `롤백_${n}번_상태로_복원`], { stdio: 'inherit' });
console.log(`\n🔙 ${n} 번 상태로 되돌렸어요.`);
