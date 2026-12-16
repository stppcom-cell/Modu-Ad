// 공유하기: 카톡/문자/메일 등 "공유 팝업"을 띄워요. (공유했으면 true, 닫거나 실패하면 false 를 돌려줘요)
//  1순위 안드로이드 앱의 공유 기능(Capacitor Share)  2순위 브라우저 공유창(폰 크롬/사파리)  3순위 링크 복사
import { toast } from './dom.js';

export async function shareLink({ title = '참말로유', text = '', url = location.href } = {}) {
  try {
    const cap = window.Capacitor?.Plugins?.Share;
    if (cap?.share) { await cap.share({ title, text, url, dialogTitle: '공유하기' }); return true; }
    if (navigator.share) { await navigator.share({ title, text, url }); return true; }
  } catch (e) {
    if (e && (e.name === 'AbortError' || /cancel/i.test(String(e.message)))) return false; // 사용자가 닫음
  }
  try { await navigator.clipboard.writeText(`${text ? text + '\n' : ''}${url}`); toast('공유 창을 열 수 없어 링크를 복사했어요. 붙여넣어 보내세요!'); return true; }
  catch { toast('이 기기에서는 공유할 수 없어요'); return false; }
}
