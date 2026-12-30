(function () {
  'use strict';
  // Observed entry buttons and the verified HTTPS classroom entry only.
  // The extraction returns bounded state, never URLs or credentials.
  var prefix = '/https/77726476706e69737468656265737421e1ff5bd225256b5d300d8db9d6562d/';
  function result(state, stage, reason, directNoEntry) {
    var value = {state: state, stage: stage || '', reason: reason || ''};
    if (directNoEntry === true) value.directNoEntry = true;
    return JSON.stringify(value);
  }
  if (location.protocol !== 'https:' || location.port || location.username || location.password) return result('untrusted', '', 'scheme');
  // A WebVPN upstream error is a successfully loaded document, not a
  // WebView transport error. Return only a category, never its URL/details.
  var vpnFailureText = location.protocol === 'https:' && !location.port &&
    location.hostname === 'webvpn.bucm.edu.cn' && document.body
    ? (document.body.innerText || '').slice(0, 32768) : '';
  if (/该网站无法访问/.test(vpnFailureText) &&
      /CONNECTION_FAILED/.test(vpnFailureText) &&
      /错误代码/.test(vpnFailureText)) {
    return JSON.stringify({state: 'serviceUnavailable', reason: 'upstream-connection'});
  }
  var vpn = location.hostname === 'webvpn.bucm.edu.cn';
  var direct = location.hostname === 'qhz.bucm.edu.cn';
  if (location.hostname === 'cas.bucm.edu.cn') {
    return /^\/+cas\/+login\/?$/.test(location.pathname) ? result('authentication') : result('untrusted', '', 'route');
  }
  if (!vpn && !direct) return result('untrusted', '', 'host');
  // The teaching app can require a separate CAS step inside WebVPN. The
  // portal session is already present, so keep the school's form in this view.
  if (vpn && /^\/https\/[a-f0-9]+\/cas\/+login\/?$/i.test(location.pathname)) {
    var services = new URL(location.href).searchParams.getAll('service');
    if (services.length === 1 && services[0] === 'https://qhz.bucm.edu.cn/bd/auth/authLogin') {
      return result('serviceAuthentication', 'platform');
    }
  }
  var root = vpn && (location.pathname === '/' ||
    /^\/portal\/?$/i.test(location.pathname) && /^WebVPN\b/i.test(document.title) ||
    /^\/[a-z0-9_-]+\/portal\/?$/i.test(location.pathname) &&
    !/^\/https?(?:-\d+)?\//i.test(location.pathname) && /^WebVPN\b/i.test(document.title));
  var cc = direct && /^\/cc\/?$/.test(location.pathname) || vpn &&
    (location.pathname === prefix + 'cc/' || location.pathname === prefix + 'cc');
  var body = document.body ? document.body.innerText : '';
  var portalReady = root && /^WebVPN\b/i.test(document.title) &&
    /最近访问/.test(body) && /办公系统|业务系统|其他资源/.test(body);
  var nativeVpn = vpn && !/^\/https?(?:-\d+)?\//i.test(location.pathname);
  // Authentication can be hosted on a native WebVPN login route rather than
  // '/'. Detect only presence/state, never field values or iframe contents.
  if (nativeVpn && !portalReady && (/^#\/?login(?:[/?]|$)/i.test(location.hash) ||
      /统一认证扫码|扫码登录/.test(body) || document.querySelector('input[type="password"]') || document.querySelector('iframe'))) return result('authentication');
  if (!root && !cc) return result('untrusted', '', 'route');
  if (/^#\/?login(?:[/?]|$)/i.test(location.hash) || document.querySelector('input[type="password"]')) return result('authentication');
  if (Array.from(document.querySelectorAll('.el-dialog__wrapper,.el-message-box__wrapper')).some(function (node) { return node.getClientRects().length; })) return result('waiting', root ? 'portal' : 'platform', 'modal');
  // Follow the portal's current resource entry, including its own query. The
  // native timeout recovery can still open the dedicated page from a stuck cc.
  var element;
  if (root) {
    element = Array.from(document.querySelectorAll('a')).find(function (node) {
      return node.getClientRects().length && node.textContent.includes('智慧教学平台');
    });
    if (!element) element = Array.from(document.querySelectorAll('*')).slice(0, 6000).find(function (node) {
      return !node.children.length && node.getClientRects().length && node.textContent.trim() === '智慧教学平台';
    });
  } else {
    element = Array.from(document.querySelectorAll('*')).slice(0, 6000).find(function (node) {
      return !node.children.length && node.getClientRects().length && node.textContent.trim() === '课程平台';
    });
  }
  if (!element) {
    // Only a settled, direct classroom page with no visible school entry
    // may request the one-time dedicated fallback. Any login, verification
    // or manual prompt, iframe, popup or unfinished DOM keeps the field off.
    var domReady = !!document.body &&
      (document.readyState === 'interactive' || document.readyState === 'complete');
    var interactionPrompt = /登录|统一认证|身份认证|扫码|二维码|扫一扫|验证|滑块|手动|请点击|微信|\b(?:sign\s*in|log\s*in|captcha)\b/i
      .test((body || '').replace(/退出登录|注销登录|已登录/g, ''));
    var loadingText = /加载中|正在加载|请稍候|loading/i.test(body || '');
    var visiblePopup = Array.from(document.querySelectorAll(
      '.el-dialog__wrapper,.el-message-box__wrapper,.el-dialog,.el-message-box,.v-modal,.ant-modal,.el-loading-mask,.el-loading-spinner,[role="dialog"],[role="alertdialog"],dialog[open]'
    )).some(function (node) { return node.getClientRects().length; });
    var directNoEntry = direct && cc && !root && domReady &&
      !interactionPrompt && !loadingText && !visiblePopup && !document.querySelector('iframe');
    return result('waiting', root ? 'portal' : 'platform', 'no-entry', directNoEntry);
  }
  var base = root ? 'cc' : 'coursePlatform';
  function target(value) {
    try {
      var url = new URL(value, location.href);
      if (url.username || url.password) return null;
      var path = '/' + base;
      if (url.origin === 'https://qhz.bucm.edu.cn' && (url.pathname === path || url.pathname === path + '/')) {
        if (vpn) {
          var mapped = new URL(prefix + url.pathname.slice(1), location.origin);
          mapped.search = url.search; mapped.hash = url.hash;
          return mapped.href;
        }
        return url.href;
      }
      if (vpn && url.origin === 'https://webvpn.bucm.edu.cn' &&
          (url.pathname === prefix + base || url.pathname === prefix + base + '/')) return url.href;
    } catch (_) { /* Never return exception payloads or the target. */ }
    return null;
  }
  var original = window.open, opened = false, blocked = false;
  try {
    // Both observed handlers call window.open synchronously. Convert just this
    // button's call into validated same-view navigation; leave popup policy off.
    window.open = function (value) {
      var next = typeof value === 'string' ? target(value) : null;
      if (!next || opened) { blocked = true; return null; }
      opened = true;
      setTimeout(function () { location.assign(next); }, 0);
      return null;
    };
    element.click();
  } catch (_) { blocked = true; }
  finally { window.open = original; }
  return result(opened ? 'opening' : blocked ? 'blocked' : 'waiting', root ? 'portal' : 'platform');
})();
