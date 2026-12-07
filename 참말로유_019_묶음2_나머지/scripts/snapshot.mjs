// 현재 상태를 "번호 붙은 저장본"으로 남깁니다.  사용법:  node scripts/snapshot.mjs "설명"
// 결과: git 커밋 "007_설명" + 태그 v007 + _versions/007_설명.zip (백업용)
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';

const git = (...args) => execFileSync('git', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();

const msg = process.argv.slice(2).join(' ').trim() || '변경사항';

let last = 0;
try {
  const tags = git('tag', '-l', 'v[0-9][0-9][0-9]').split('\n').filter(Boolean);
  last = Math.max(0, ...tags.map((t) => Number(t.slice(1))));
} catch { /* 첫 저장 */ }

const n = String(last + 1).padStart(3, '0');
const title = `${n}_${msg}`;

git('add', '-A');
try {
  git('commit', '-q', '-m', title);
} catch {
  console.log('바뀐 내용이 없어서 새로 저장하지 않았어요.');
  process.exit(0);
}
git('tag', `v${n}`);

try {
  fs.mkdirSync('_versions', { recursive: true });
  const safe = title.replace(/[\\/:*?"<>|\s]+/g, '_');
  git('archive', '--format=zip', '-o', `_versions/${safe}.zip`, 'HEAD');
} catch { /* zip 백업은 실패해도 괜찮아요 */ }

console.log(`✅ ${title} 저장 완료`);
