// 시작 화면은 '안드로이드 앱'에서만 보여줘요. 웹 브라우저에서는 바로 지워요.
(() => {
  const splash = document.getElementById('splash');
  if (!splash) return;
  const fromApp = document.referrer.startsWith('android-app://com.chamarou.twa');
  const installed = /Android/i.test(navigator.userAgent) && window.matchMedia('(display-mode: standalone)').matches;
  if (fromApp || installed) splash.querySelector('img').loading = 'eager';
  else splash.remove();
})();
