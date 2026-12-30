const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync(require('node:path').join(__dirname, '../assets/classroom-entry.js'), 'utf8');
const prefix = '/https/77726476706e69737468656265737421e1ff5bd225256b5d300d8db9d6562d/';
function run(address, target, {password = false, iframe = false, modal = false, popup = false, label, throwing = false, noOpen = false, body = '', cardsOnly = false, readyState = 'complete', hasBody = true, title = 'WebVPN - 资源站点'} = {}) {
  const location = new URL(address), assigned = [], pending = [];
  location.assign = value => assigned.push(value);
  const original = () => {throw Error('Native popup must never be opened');};
  const window = {open: original};
  let clicks = 0;
  const element = {textContent: label ?? (location.pathname === '/' ? '智慧教学平台 https://qhz.bucm.edu.cn/cc/' : '课程平台'), children: [], getClientRects: () => [{}], click() {clicks++;if (throwing) throw Error('Synthetic click error');if (!noOpen) window.open(target, '_blank');}};
  const document = {title, readyState, body: hasBody ? {innerText: body} : null, querySelector: selector => selector === 'iframe' ? iframe ? {} : null : password ? {} : null,
    querySelectorAll: selector => selector.includes('[role="dialog"]') ? popup ? [element] : [] : selector.startsWith('.el-') ? modal ? [element] : [] : cardsOnly && selector === 'a' ? [] : [element]};
  const result = JSON.parse(vm.runInNewContext(source, {window, location, document, URL, setTimeout: fn => pending.push(fn)}));
  assert.equal(window.open, original);
  assert.equal(assigned.length, 0); // navigation waits until the result is returned.
  pending.forEach(fn => fn());
  return {result, assigned, clicks};
}
const hasDirectNoEntry = result => Object.prototype.hasOwnProperty.call(result, 'directNoEntry');
const assertDirectNoEntryAbsent = result => assert.equal(hasDirectNoEntry(result), false);
const resource = 'https://webvpn.bucm.edu.cn' + prefix + 'cc/?synthetic-session=NEVER_EXPORT';
const root = run('https://webvpn.bucm.edu.cn/', resource);
assert.equal(root.result.state, 'opening');assert.equal(root.assigned[0], resource);
assert(!JSON.stringify(root.result).includes('NEVER_EXPORT'));
const card = run('https://webvpn.bucm.edu.cn/', resource, {cardsOnly: true, label: '智慧教学平台'});
assert.equal(card.result.state, 'opening');assert.equal(card.assigned[0], resource);
const mobile = run('https://webvpn.bucm.edu.cn/synthetic/portal', resource, {cardsOnly: true, label: '智慧教学平台'});
assert.equal(mobile.result.state, 'opening');assert.equal(mobile.assigned[0], resource);
assert.equal(run('https://webvpn.bucm.edu.cn/synthetic/portal', resource, {title: 'Other platform'}).result.state, 'untrusted');
assert.equal(run('https://webvpn.bucm.edu.cn/https/portal', resource).result.state, 'untrusted');
const platform = run('https://webvpn.bucm.edu.cn' + prefix + 'cc/', 'https://qhz.bucm.edu.cn/coursePlatform?synthetic-session=NEVER_EXPORT#/courseCenter/index');
assert.equal(platform.result.state, 'opening');
assert.equal(platform.assigned[0], 'https://webvpn.bucm.edu.cn' + prefix + 'coursePlatform?synthetic-session=NEVER_EXPORT#/courseCenter/index');
assert(!JSON.stringify(platform.result).includes('NEVER_EXPORT'));
assert.equal(run('https://qhz.bucm.edu.cn/cc/', 'https://qhz.bucm.edu.cn/coursePlatform/').assigned[0], 'https://qhz.bucm.edu.cn/coursePlatform/');
const directSupported = run('https://qhz.bucm.edu.cn/cc/', 'https://qhz.bucm.edu.cn/coursePlatform/?synthetic-session=NEVER_EXPORT#/courseCenter/index');
assert.equal(directSupported.result.state, 'opening');
assert.equal(directSupported.result.stage, 'platform');
assert.equal(directSupported.result.reason, '');
assert.equal(directSupported.clicks, 1);
assert.deepEqual(directSupported.assigned, ['https://qhz.bucm.edu.cn/coursePlatform/?synthetic-session=NEVER_EXPORT#/courseCenter/index']);
assert(!JSON.stringify(directSupported.result).includes('NEVER_EXPORT'));
const directWaiting = run('https://qhz.bucm.edu.cn/cc/', resource, {label: '无关资源'});
assert.equal(directWaiting.result.state, 'waiting');
assert.equal(directWaiting.result.stage, 'platform');
assert.equal(directWaiting.result.reason, 'no-entry');
assert.equal(directWaiting.result.directNoEntry, true);
assert.deepEqual(Object.keys(directWaiting.result).sort(), ['directNoEntry', 'reason', 'stage', 'state']);
assert.equal(directWaiting.clicks, 0);
assert.deepEqual(directWaiting.assigned, []);
for (const bad of ['http://qhz.bucm.edu.cn/coursePlatform/', 'https://evil.test/coursePlatform/', 'https://qhz.bucm.edu.cn:8880/coursePlatform/', 'https://user@qhz.bucm.edu.cn/coursePlatform/', 'https://webvpn.bucm.edu.cn/https/other/coursePlatform/', 'https://qhz.bucm.edu.cn/other/', 'https://i.bucm.edu.cn/cc/', 'https://i.bucm.edu.cn/coursePlatform/']) {
  const result = run('https://webvpn.bucm.edu.cn' + prefix + 'cc/', bad);
  assert.equal(result.result.state, 'blocked');assert.deepEqual(result.assigned, []);
}
for (const page of ['https://webvpn.bucm.edu.cn.evil.test/', 'http://webvpn.bucm.edu.cn/', 'https://webvpn.bucm.edu.cn/https/other/cc/', 'https://qhz.bucm.edu.cn/coursePlatform/']) {
  const result = run(page, resource);assert.equal(result.result.state, 'untrusted');assert.equal(result.clicks, 0);
}
// The numeric portal is still rejected as an entry host, including unknown paths.
for (const [page, reason] of [
  ['https://i.bucm.edu.cn/', 'host'],
  ['https://i.bucm.edu.cn/tp_nup/', 'host'],
  ['https://i.bucm.edu.cn/tp_up/', 'host'],
  ['https://i.bucm.edu.cn/cc/', 'host'],
  ['https://i.bucm.edu.cn/tp_nup/?synthetic-session=NEVER_EXPORT', 'host'],
  ['https://qhz.bucm.edu.cn/unknown/', 'route'],
  ['https://qhz.bucm.edu.cn/cc/extra', 'route'],
  ['https://qhz.bucm.edu.cn/tp_nup/', 'route'],
]) {
  const result = run(page, 'https://qhz.bucm.edu.cn/cc/?synthetic-session=NEVER_EXPORT', {label: '智慧教学平台', title: '数字北中医', body: '最近访问 办公系统 业务系统 其他资源'});
  assert.equal(result.result.state, 'untrusted');
  assert.equal(result.result.stage, '');
  assert.equal(result.result.reason, reason);
  assert.equal(result.clicks, 0);
  assert.deepEqual(result.assigned, []);
  assert(!JSON.stringify(result.result).includes('NEVER_EXPORT'));
}
assert.equal(run('https://webvpn.bucm.edu.cn/#/login', resource).result.state, 'authentication');
assert.equal(run('https://webvpn.bucm.edu.cn/', resource, {password: true}).clicks, 0);
assert.equal(run('https://webvpn.bucm.edu.cn/', resource, {label: '无关资源', body: '统一认证扫码'}).result.state, 'authentication');
assert.equal(run('https://qhz.bucm.edu.cn/cc/', resource, {modal: true}).clicks, 0);
assert.equal(run('https://qhz.bucm.edu.cn/cc/', resource, {throwing: true}).result.state, 'blocked');
// A verified portal may render before its resource is available. Wait for the
// school link and keep its query rather than jumping to a static course route.
for (const route of ['/', '/portal', '/synthetic/portal']) {
  const address = 'https://webvpn.bucm.edu.cn'+route;
  const portal = {body:'最近访问 办公系统 业务系统 其他资源'};
  const visible = run(address,resource,{...portal,label:'智慧教学平台'});
  assert.equal(visible.result.state,'opening');
  assert.equal(visible.clicks,1);
  assert.deepEqual(visible.assigned,[resource]);
  assert(!JSON.stringify(visible.result).includes('NEVER_EXPORT'));
  const missing = run(address,resource,{...portal,label:'数字北中医'});
  assert.equal(missing.result.state,'waiting');
  assert.equal(missing.result.reason,'no-entry');
  assert.equal(missing.clicks,0);
  assert.deepEqual(missing.assigned,[]);
}
const badPortalTarget = run('https://webvpn.bucm.edu.cn/', 'https://webvpn.bucm.edu.cn.example/cc/', {body:'最近访问 办公系统'});
assert.equal(badPortalTarget.result.state, 'blocked');
assert.deepEqual(badPortalTarget.assigned, []);
const framed=run('https://webvpn.bucm.edu.cn/',resource,{iframe:true,label:'无关资源'});
assert.equal(framed.result.state,'authentication');assert.equal(framed.clicks,0);
assert.deepEqual(framed.assigned,[]);
for (const options of [{body:'统一认证扫码'},{iframe:true},{password:true}]) {
  const login=run('https://webvpn.bucm.edu.cn/synthetic/sign-in',resource,{label:'无关资源',...options});
  assert.equal(login.result.state,'authentication');assert.equal(login.clicks,0);assert.deepEqual(login.assigned,[]);
}
assert.equal(run('https://webvpn.bucm.edu.cn/https/other/login',resource,{body:'统一认证扫码'}).result.state,'untrusted');
const serviceLogin = 'https://webvpn.bucm.edu.cn/https/' + '1'.repeat(62) + '/cas/login?service=';
const classroomService = encodeURIComponent('https://qhz.bucm.edu.cn/bd/auth/authLogin');
const serviceResult = run(serviceLogin + classroomService, resource, {password: true});
assert.equal(serviceResult.result.state, 'serviceAuthentication');
assert.equal(serviceResult.clicks, 0);
assert.deepEqual(serviceResult.assigned, []);
for (const service of ['', encodeURIComponent('http://qhz.bucm.edu.cn/bd/auth/authLogin'),
  encodeURIComponent('https://qhz.bucm.edu.cn.evil.test/bd/auth/authLogin'),
  encodeURIComponent('https://qhz.bucm.edu.cn/bd/auth/other'), classroomService + '&service=' + classroomService]) {
  assert.equal(run(serviceLogin + service, resource, {password: true}).result.state, 'untrusted');
}
assert.equal(run('https://webvpn.bucm.edu.cn/',resource,{label:'无关资源'}).result.reason,'no-entry');
assert.equal(run('https://webvpn.bucm.edu.cn/portal',resource,{label:'数字北中医',body:'最近访问 办公系统',title:'Other platform'}).result.state,'untrusted');
// An official CAS document is a confirmed challenge, while a generic HTML page
// that merely mentions login or unified authentication is not.
assert.equal(run('https://cas.bucm.edu.cn/cas/login?service=' + encodeURIComponent('https://qhz.bucm.edu.cn/cc/'), resource).result.state, 'authentication');
assert.equal(run('https://cas.bucm.edu.cn/synthetic/not-login', resource).result.state, 'untrusted');
const genericHtml = run('https://webvpn.bucm.edu.cn/', resource, {
  title: 'WebVPN - 资源站点',
  label: '无关资源',
  body: '欢迎访问学校门户，请登录后使用统一身份认证服务',
});
assert.equal(genericHtml.result.state, 'waiting');
assert.equal(genericHtml.result.reason, 'no-entry');
assert.equal(genericHtml.clicks, 0);
assert.deepEqual(genericHtml.assigned, []);
// A single-page login route on a verified WebVPN portal is still auth.
const spaPortalLogin = run('https://webvpn.bucm.edu.cn/synthetic/portal#/login', resource, {
  title: 'WebVPN - 资源站点',
  label: '智慧教学平台',
  body: '最近访问 办公系统 业务系统 其他资源',
});
assert.equal(spaPortalLogin.result.state, 'authentication');
assert.equal(spaPortalLogin.clicks, 0);
assert.deepEqual(spaPortalLogin.assigned, []);
console.log('Classroom automatic entry checks passed; no credentials or school network used.');

// Synthetic proxy HTML may contain a frame/login link: errors take precedence.
const proxyFailure = '出错啦！该网站无法访问！ 错误代码：CONNECTION_FAILED 错误信息：synthetic-only';
for (const path of ['/', '/http/synthetic/cc/', prefix + 'coursePlatform/']) {
  const failure = run('https://webvpn.bucm.edu.cn' + path, resource,
    {body: proxyFailure, iframe: true, password: true});
  assert.equal(failure.result.state, 'serviceUnavailable');
  assert.equal(failure.clicks, 0); assert.deepEqual(failure.assigned, []);
  assert(!JSON.stringify(failure.result).includes('synthetic-only'));
}
assert.notEqual(run('https://webvpn.bucm.edu.cn/', resource,
  {body: '普通说明 CONNECTION_FAILED', iframe: true}).result.state, 'serviceUnavailable');
assert.equal(run('https://evil.test/',resource,{body:proxyFailure}).result.state,'untrusted');

// directNoEntry is a strict positive signal for a settled direct /cc page with
// no visible entry and no login, verification, manual or popup prompt.
for (const address of [
  'https://qhz.bucm.edu.cn/cc',
  'https://qhz.bucm.edu.cn/cc/',
  'https://qhz.bucm.edu.cn/cc/?synthetic-session=NEVER_EXPORT',
]) {
  for (const readyState of ['interactive', 'complete']) {
    const direct = run(address, resource, {label: '无关资源', body: '欢迎使用智慧教学平台', readyState});
    assert.equal(direct.result.state, 'waiting');
    assert.equal(direct.result.stage, 'platform');
    assert.equal(direct.result.reason, 'no-entry');
    assert.equal(direct.result.directNoEntry, true);
    assert.deepEqual(Object.keys(direct.result).sort(), ['directNoEntry', 'reason', 'stage', 'state']);
    assert.equal(direct.clicks, 0);
    assert.deepEqual(direct.assigned, []);
    assert(!JSON.stringify(direct.result).includes('NEVER_EXPORT'));
  }
}
// VPN and CAS documents never qualify, even when waiting with no entry.
for (const address of [
  'https://webvpn.bucm.edu.cn/',
  'https://webvpn.bucm.edu.cn/portal',
  'https://webvpn.bucm.edu.cn' + prefix + 'cc/',
]) {
  const vpnWaiting = run(address, resource, {label: '无关资源', body: '最近访问 办公系统 业务系统 其他资源'});
  assert.equal(vpnWaiting.result.state, 'waiting');
  assert.equal(vpnWaiting.result.reason, 'no-entry');
  assertDirectNoEntryAbsent(vpnWaiting.result);
  assert.equal(vpnWaiting.clicks, 0);
  assert.deepEqual(vpnWaiting.assigned, []);
}
for (const [address, state] of [
  ['https://cas.bucm.edu.cn/cas/login?service=' + encodeURIComponent('https://qhz.bucm.edu.cn/cc/'), 'authentication'],
  ['https://cas.bucm.edu.cn/synthetic/not-login', 'untrusted'],
]) {
  const cas = run(address, resource, {label: '无关资源'});
  assert.equal(cas.result.state, state);
  assertDirectNoEntryAbsent(cas.result);
  assert.equal(cas.clicks, 0);
}
// Visible dialogs, login forms, QR/verification and manual prompts do not qualify.
const directModal = run('https://qhz.bucm.edu.cn/cc/', resource, {modal: true});
assert.equal(directModal.result.state, 'waiting');
assert.equal(directModal.result.stage, 'platform');
assert.equal(directModal.result.reason, 'modal');
assertDirectNoEntryAbsent(directModal.result);
assert.equal(directModal.clicks, 0);
const directPopup = run('https://qhz.bucm.edu.cn/cc/', resource, {label: '无关资源', popup: true});
assert.equal(directPopup.result.state, 'waiting');
assert.equal(directPopup.result.reason, 'no-entry');
assertDirectNoEntryAbsent(directPopup.result);
assert.equal(directPopup.clicks, 0);
for (const options of [
  {password: true},
  {iframe: true},
  {body: '统一认证扫码'},
  {body: '请使用企业微信扫码'},
  {body: '打开手机扫一扫'},
  {body: '请输入验证码'},
  {body: '安全验证'},
  {body: '请点击按钮继续'},
  {body: '请手动进入课程平台'},
  {body: 'CAS统一身份认证登录'},
  {body: '用户登录'},
  {body: '立即登录'},
  {body: '登录'},
  {body: 'Sign in'},
  {body: '请完成验证'},
]) {
  const directPrompt = run('https://qhz.bucm.edu.cn/cc/', resource, {label: '无关资源', ...options});
  assert.equal(directPrompt.result.state, options.password ? 'authentication' : 'waiting');
  if (!options.password) assert.equal(directPrompt.result.reason, 'no-entry');
  assertDirectNoEntryAbsent(directPrompt.result);
  assert.equal(directPrompt.clicks, 0);
  assert.deepEqual(directPrompt.assigned, []);
}
const directLoginRoute = run('https://qhz.bucm.edu.cn/cc/#/login', resource, {label: '无关资源'});
assert.equal(directLoginRoute.result.state, 'authentication');
assertDirectNoEntryAbsent(directLoginRoute.result);
assert.equal(directLoginRoute.clicks, 0);
// An unfinished DOM, missing body or unknown route keeps the field absent.
for (const options of [{readyState: 'loading'}, {readyState: null}, {hasBody: false}]) {
  const notReady = run('https://qhz.bucm.edu.cn/cc/', resource, {label: '无关资源', ...options});
  assert.equal(notReady.result.state, 'waiting');
  assert.equal(notReady.result.stage, 'platform');
  assert.equal(notReady.result.reason, 'no-entry');
  assertDirectNoEntryAbsent(notReady.result);
  assert.equal(notReady.clicks, 0);
  assert.deepEqual(notReady.assigned, []);
}
for (const body of ['加载中…', '正在加载课程平台', '请稍候', 'Loading']) {
  const loading = run('https://qhz.bucm.edu.cn/cc/', resource, {label: '无关资源', body});
  assert.equal(loading.result.state, 'waiting');
  assert.equal(loading.result.stage, 'platform');
  assert.equal(loading.result.reason, 'no-entry');
  assertDirectNoEntryAbsent(loading.result);
  assert.equal(loading.clicks, 0);
  assert.deepEqual(loading.assigned, []);
}
for (const [address, reason] of [
  ['http://qhz.bucm.edu.cn/cc/', 'scheme'],
  ['https://evil.test/cc/', 'host'],
  ['https://qhz.bucm.edu.cn/unknown/', 'route'],
  ['https://qhz.bucm.edu.cn/cc/extra', 'route'],
  ['https://qhz.bucm.edu.cn/tp_nup/', 'route'],
]) {
  const unknown = run(address, resource, {label: '无关资源', body: '欢迎使用智慧教学平台'});
  assert.equal(unknown.result.state, 'untrusted');
  assert.equal(unknown.result.reason, reason);
  assertDirectNoEntryAbsent(unknown.result);
  assert.equal(unknown.clicks, 0);
}
// A click that does not navigate, is rejected or throws is never a direct no-entry.
const noNavigation = run('https://qhz.bucm.edu.cn/cc/', resource, {noOpen: true});
assert.equal(noNavigation.result.state, 'waiting');
assert.equal(noNavigation.result.stage, 'platform');
assert.equal(noNavigation.result.reason, '');
assertDirectNoEntryAbsent(noNavigation.result);
assert.equal(noNavigation.clicks, 1);
assert.deepEqual(noNavigation.assigned, []);
const rejectedNavigation = run('https://qhz.bucm.edu.cn/cc/', 'https://evil.test/coursePlatform/', {label: '课程平台'});
assert.equal(rejectedNavigation.result.state, 'blocked');
assertDirectNoEntryAbsent(rejectedNavigation.result);
const clickError = run('https://qhz.bucm.edu.cn/cc/', resource, {throwing: true});
assert.equal(clickError.result.state, 'blocked');
assertDirectNoEntryAbsent(clickError.result);
const directOpening = run('https://qhz.bucm.edu.cn/cc/', 'https://qhz.bucm.edu.cn/coursePlatform/', {label: '课程平台'});
assert.equal(directOpening.result.state, 'opening');
assertDirectNoEntryAbsent(directOpening.result);
console.log('Direct no-entry positive and negative checks passed; no credentials or school network used.');
