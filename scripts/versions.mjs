// 저장된 번호 목록 보기.  사용법:  node scripts/versions.mjs
import { execFileSync } from 'node:child_process';

const out = execFileSync('git', ['log', '--pretty=format:%s  (%ad)', '--date=format:%Y-%m-%d %H:%M'], {
  encoding: 'utf8',
}).trim();

console.log(out ? '📚 저장된 단계 목록 (위가 최신)\n\n' + out : '아직 저장된 단계가 없어요.');
