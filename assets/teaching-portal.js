// Official WebVPN resource discovery for read-only undergraduate queries.
const tidy = node => (node?.innerText ?? node?.textContent ?? '').replace(/\s+/g, ' ').trim();
const signedOut = doc => /新教务系统|CAS统一身份认证登录|统一认证扫码|用户登录/.test(doc.body?.innerText?.slice(0, 8192) ?? '') ||
  !!doc.querySelector('input[type=password]');
const state = status => ({status});

if (window !== window.top || location.origin !== origin) return state('unsupported');
if (signedOut(document)) return state('login');
if (origin !== 'https://webvpn.bucm.edu.cn' || prefix ||
    !/^(?:\/|\/(?:[a-z0-9_-]+\/)?portal\/?)$/i.test(location.pathname)) return state('unsupported');
if (/^#\/?login(?:[/?]|$)/i.test(location.hash)) return state('login');
const matches = [...document.querySelectorAll('a')].filter(a =>
  tidy(a.querySelector('h2')) === '本科教务系统' && a.getClientRects().length);
if (!matches.length) return state('waiting');
const roots = new Set();
function capture(value) {
  const url = new URL(value, location.href);
  const webvpn = /^\/https\/[a-f\d]{24,128}\/(?:jsxsd\/(?:framework\/xsMain_bzy\.html)?)?$/i;
  if (url.origin !== origin || url.username || url.password || !webvpn.test(url.pathname)) return;
  roots.add(url.pathname.split('/').slice(0, 3).join('/'));
}
const link = matches[0];
if (link.protocol === 'javascript:') {
  // The portal's card opens its current resource using window.open.
  const original = window.open;
  try {
    window.open = value => { capture(value); return null; };
    link.click();
  } finally {
    window.open = original;
  }
} else {
  capture(link.href);
}
if (roots.size !== 1) return state('unsupported');
return {status: 'resource', prefix: [...roots][0]};
