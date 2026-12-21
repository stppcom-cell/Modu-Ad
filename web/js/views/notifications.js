// 알림: 내 광고에 하트·댓글·공유가 오면 종류별로 "N개" 한 줄로 묶어서 보여줘요 (알림 폭탄 방지)
import { h, add, fill, icon, timeAgo } from '../lib/dom.js';
import { getNotifications, markNotificationsRead } from '../services/api.js';
import { subbar } from '../components/tabbar.js';
import { splitPost } from '../lib/content.js';
import { friendlyError } from '../lib/errors.js';
import { go } from '../router.js';
import { state, emit } from '../state.js';

const KINDS = {
  like: { icon: 'heart', one: '내 광고에 하트가 도착했어요', many: (n) => `내 광고에 하트 ${n}개가 도착했어요` },
  comment: { icon: 'comment', one: '내 광고에 댓글이 달렸어요', many: (n) => `내 광고에 댓글 ${n}개가 달렸어요` },
  share: { icon: 'share', one: '내 광고가 공유됐어요', many: (n) => `내 광고가 ${n}번 공유됐어요` },
  // 만료 알림: 광고를 누르면 글 화면의 "끌어올리기" 버튼으로 바로 갈 수 있어요
  expire_soon: { icon: 'bell', one: '내 광고가 곧 만료돼요', many: () => '내 광고가 곧 만료돼요',
    sub: (n) => `${daysLeft(n.expires_at)}일 뒤 노출이 끝나요. 끌어올리기로 미리 다시 올릴 수 있어요` },
  expire_today: { icon: 'bell', one: '오늘 광고 노출 기간이 끝나요', many: () => '오늘 광고 노출 기간이 끝나요',
    sub: () => '끌어올리기로 다시 올리거나, 새 광고로 다시 등록할 수 있어요' },
};

// 남은 일수 (올림, 최소 1일)
const daysLeft = (iso) => Math.max(1, Math.ceil((new Date(iso).getTime() - Date.now()) / 86400e3));

export async function render() {
  const list = h('div', { class: 'notif-list' }, h('div', { class: 'skeleton', style: { height: '90px', margin: '16px' } }));
  const root = h('main', { class: 'page no-nav' }, subbar('알림', { onBack: () => go('/home') }), list);

  getNotifications().then(async (d) => {
    const items = d?.items || [];
    fill(list, ...(items.length ? items.map((n) => {
      const k = KINDS[n.kind] || KINDS.like;
      return h('button', { class: `notif ${n.read ? '' : 'new'}`, onclick: () => go(`/post/${n.post_id}`) },
        h('span', { class: 'n-ico' }, icon(k.icon, 20)),
        h('span', { class: 'n-tx' },
          h('b', null, n.count > 1 ? k.many(n.count) : k.one),
          k.sub ? h('small', null, k.sub(n)) : '',
          h('small', null, `“${splitPost(n.content).title}” · ${timeAgo(n.updated_at)}`)),
        icon('chevronRight', 18));
    })
      : [h('p', { class: 'muted', style: { padding: '40px 16px', textAlign: 'center' } }, '아직 알림이 없어요.\n내 광고에 하트·댓글이 오거나 공유되면 여기에 알려 드려요!')]));
    if (d?.unread > 0) {            // 화면을 열었으니 읽음 처리
      await markNotificationsRead().catch(() => {});
      state.unread = 0; emit('unread', 0);
    }
  }).catch((e) => fill(list, h('p', { class: 'muted', style: { padding: '30px 16px' } }, friendlyError(e))));
  return { el: root };
}
