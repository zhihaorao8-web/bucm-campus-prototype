// Exercise the exact asynchronous WebView probe with synthetic DOM nodes only.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const dart = fs.readFileSync(path.join(__dirname, '../mobile/lib/platform/campus_native_login.dart'), 'utf8');
const script = dart.match(/static const _script = r'''([\s\S]*?)'''/);
assert.ok(script, 'Missing campus login probe');
const probe = new vm.Script('(async () => {' + script[1] + '})()');

async function read(boxes, plain = '') {
  const service = 'https://example.org/synthetic';
  const location = new URL('https://cas.bucm.edu.cn/cas/login?service=' + encodeURIComponent(service));
  class HTMLFormElement {}
  class HTMLInputElement {}
  const visible = {getClientRects: () => [1]};
  const submit = {...visible, hasAttribute: () => false, click: () => assert.fail('unexpected submit')};
  const innerText = ['短信验证', plain, ...boxes.filter(b => !b.hidden).map(b => b.text)].join('\n');
  const loginForm = Object.assign(new HTMLFormElement(), {
    method: 'post', action: location.href, contains: el => el === submit, innerText,
  });
  const PM1 = Object.assign(new HTMLInputElement(), visible, {type: 'text', maxLength: 6, form: loginForm});
  const document = {
    body: {innerText},
    getElementById: id => ({loginForm, PM1, index_login_btn: submit})[id],
    querySelectorAll: selectors => boxes
      .filter(b => selectors.split(/,\s*/).includes(b.selector))
      .map(b => ({...visible, innerText: b.text, hidden: b.hidden})),
  };
  const window = {};
  window.top = window;
  const result = await probe.runInNewContext({
    document, location, window, URL, HTMLFormElement, HTMLInputElement,
    getComputedStyle: el => ({visibility: el.hidden ? 'hidden' : 'visible'}),
    address: location.href, service, account: null, password: null, code: null,
    action: null, phone: null, captcha: null, mobileCode: null,
  });
  assert.equal(result.form, 'sms');
  return [result.error, result.smsSent];
}

async function run() {
  const sent = {selector: '.tips', text: '短信验证码已发送，请查收。'};
  const instruction = {selector: '#msg', text: '请输入短信验证码'};
  const error = text => ({selector: '.alert-danger', text});
  assert.deepEqual(await read([], sent.text), ['none', true]);
  assert.deepEqual(await read([sent]), ['none', true]);
  const receipt = {selector: '.tips', text: '验证码已发送，若未收到，请稍后再试。'};
  assert.deepEqual(await read([receipt]), ['none', true]);
  assert.deepEqual(await read([instruction]), ['none', false]);
  assert.deepEqual(await read([{selector: '#msg', text: '请输入 6 位短信验证码：'}]), ['none', false]);
  assert.deepEqual(await read([sent, instruction]), ['none', true]);
  assert.deepEqual(await read([instruction], '验证码发送成功'), ['none', true]);
  assert.deepEqual(await read([error('未知异常')]), ['generic', false]);
  assert.deepEqual(await read([sent, error('未知异常')]), ['generic', false]);
  assert.deepEqual(await read([sent, {...error('验证码错误'), hidden: true}]), ['none', true]);
  for (const [message, kind] of [
    ['短信发送失败，请稍后再试', 'smsSendFailed'],
    ['验证码未发送成功', 'smsSendFailed'],
    ['今日短信发送次数已达上限', 'smsRateLimited'],
    ['短信发送失败，操作过于频繁', 'smsRateLimited'],
    ['验证码错误，请稍后再试', 'invalidSmsCode'],
    ['验证码已过期，请重新登录', 'smsExpired'],
    ['请稍后再试', 'smsRateLimited'],
  ]) {
    assert.deepEqual(await read([sent, error(message)]), [kind, false], message);
    assert.deepEqual(await read([instruction], message), [kind, false], message);
  }
  console.log('Campus SMS probe tests passed');
}

run().catch(error => { console.error(error); process.exitCode = 1; });
