// 법률 문서의 연락처/운영자 이름을 설정(config.js)에서 채워 줘요. (설정이 없으면 안내 문구를 보여줘요)
let cfg = {};
try { ({ CONFIG: cfg } = await import('./config.js')); } catch { /* 설정 없음 */ }
const map = { contact: cfg.CONTACT_EMAIL, operator: cfg.OPERATOR_NAME };
document.querySelectorAll('[data-fill]').forEach((el) => {
  const v = map[el.dataset.fill];
  el.textContent = v || '(운영자 설정 필요: .env 의 CONTACT_EMAIL / OPERATOR_NAME)';
  if (el.dataset.fill === 'contact' && v && el.tagName === 'A') el.href = `mailto:${v}`;
});
