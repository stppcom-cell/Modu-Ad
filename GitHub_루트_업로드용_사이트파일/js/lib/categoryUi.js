// 카테고리 아이콘(이모지)과 배경색. 새 카테고리는 기본 아이콘(🏷️)을 써요.
export const CAT_EMOJI = { biz: '🏪', event: '🏷️', meet: '📅', service: '🛠️', hobby: '🎨', etc: '⚪' };
export const CAT_BG = { biz: '#ffe3ea', event: '#ffe5d9', meet: '#ffe9d6', service: '#dff1ff', hobby: '#f1e4ff', etc: '#eceff3' };
export const catEmoji = (id) => CAT_EMOJI[id] || '🏷️';
export const catBg = (id) => CAT_BG[id] || '#eceff3';
