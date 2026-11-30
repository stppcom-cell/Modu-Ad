// 앱 로고(확성기). 직접 그린 단순 도형이라 저작권 걱정이 없어요.
export function megaphoneSvg(size = 28, { body = '#ffffff', ray = '#ffc83d', inner = '#bfe9d8' } = {}) {
  return `<svg width="${size}" height="${size}" viewBox="0 0 64 64" aria-hidden="true">
    <rect x="9" y="26" width="10" height="13" rx="3" fill="${body}"/>
    <path d="M18 27 40 15c3-1.6 5 .2 5 3v26c0 2.8-2 4.6-5 3L18 39z" fill="${body}"/>
    <path d="M40 18c5 8 5 20 0 28" fill="none" stroke="${inner}" stroke-width="3.5" stroke-linecap="round"/>
    <rect x="21" y="37" width="8" height="15" rx="3.5" transform="rotate(-12 25 44)" fill="${body}"/>
    <g stroke="${ray}" stroke-width="3.6" stroke-linecap="round"><path d="M51 17l5-6"/><path d="M53 28l7-2"/><path d="M53 38l7 2"/></g>
  </svg>`;
}

export function appLogo(size = 92) {
  const inner = Math.round(size * 0.62);
  return `<span class="app-logo" style="width:${size}px;height:${size}px;border-radius:${Math.round(size * 0.28)}px">${megaphoneSvg(inner)}</span>`;
}

/** 홈 배너 그림: 확성기 + 하트/별 (직접 그린 단순 도형) */
export function heroArt() {
  return `<svg viewBox="0 0 160 140" width="160" height="140" aria-hidden="true">
    <circle cx="84" cy="74" r="58" fill="#ffffff" opacity=".7"/>
    <g transform="translate(34 18) scale(1.5)">${megaphoneSvg(64, { body: '#10a373', ray: '#ffc83d', inner: '#ffffff' }).replace(/<\/?svg[^>]*>/g, '')}</g>
    <path d="M128 30c-4-8-16-3-10 6 3 4 10 8 10 8s7-4 10-8c6-9-6-14-10-6z" fill="#ff8fa3"/>
    <path d="M20 40l3 7 7 1-5 5 1 7-6-4-6 4 1-7-5-5 7-1z" fill="#ffd34d"/>
    <path d="M140 100l2 5 5 .7-3.7 3.5.9 5-4.4-2.6-4.4 2.6.9-5-3.7-3.5 5-.7z" fill="#ffd34d"/>
  </svg>`;
}
