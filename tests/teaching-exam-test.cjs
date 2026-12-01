const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, '../assets/teaching-exam.js'), 'utf8');
const portalSource = fs.readFileSync(path.join(__dirname, '../assets/teaching-portal.js'), 'utf8');
const direct = 'https://jw.bucm.edu.cn';
const vpn = 'https://webvpn.bucm.edu.cn';
const tunnel = '/https/' + 'ab'.repeat(16);
const queryPath = '/jsxsd/xsks/xsksap_query';
const resultPath = '/jsxsd/xsks/xsksap_list';
const term = '2099-2100-1';
const heads = ['序号', '考场所在校区', '考试时间', '课程名称', '考场', '主考', '备注'];
const row = cells => ({cells: cells.map(innerText => ({innerText}))});
const example = ['1', '示例校区', '2099-12-02 09:00-10:30', '合成课程', '', '', ''];

async function run({origin = direct, prefix = '', command = 'query', selected = term,
  rows = [row(example)], pathAfter = resultPath, action = '', links = [], oldFirst = false,
  destinationOrigin = origin, body = '', badTerm = false, invalidButton = false,
  portalPath = '/', documentPath = queryPath} = {}) {
  let submitted = 0;
  let load;
  const termFilter = {value: term, options: [{value: term}]};
  const category = {value: '', options: [{value: '3', innerText: '期末'}]};
  const label = {value: ''};
  const previous = {URL: 'about:blank'};
  const frame = {
    name: 'fcenter2', contentDocument: previous,
    addEventListener(type, callback) { assert.equal(type, 'load'); load = callback; },
    removeEventListener() { load = null; },
  };
  const button = {
    innerText: '查询',
    getAttribute() { return invalidButton ? 'otherAction()' : 'queryKsap2()'; },
    click() {
      submitted++;
      assert.equal(termFilter.value, selected);
      assert.equal(category.value, '3');
      label.value = '期末';
      if (oldFirst) load();
      if (badTerm) termFilter.value = '2099-2100-2';
      frame.contentDocument = {
        URL: destinationOrigin + prefix + pathAfter,
        body: {innerText: body},
        querySelector() { return null; },
        querySelectorAll() { return [{rows: [row(heads), ...rows]}]; },
      };
      load();
    },
  };
  const form = {
    method: 'post', target: 'fcenter2',
    getAttribute() { return action; },
    querySelector(selector) {
      return {
        'select[name=xnxqid]': termFilter,
        'select[name=xqlb]': category,
        'input[type=hidden][name=xqlbmc2]': label,
      }[selector];
    },
    querySelectorAll() { return [button]; },
  };
  const window = {};
  window.top = window;
  const original = () => { throw Error('Unexpected popup'); };
  window.open = original;
  const document = {
    getElementById: () => form,
    querySelector: selector => selector === 'iframe[name="fcenter2"]' ? frame : null,
    querySelectorAll: () => links.map(target => ({
      protocol: 'javascript:', href: 'javascript:void(0)',
      getClientRects: () => ({length: 1}),
      querySelector: () => ({innerText: '本科教务系统'}),
      click: () => window.open(target),
    })),
    body: {innerText: ''},
  };
  const location = new URL(origin + (command === 'portal' ? portalPath : prefix + documentPath));
  const script = command === 'portal' ? portalSource : source;
  const result = await vm.runInNewContext(`(async () => {${script}\n})()`, {
    document, window, location, URL, origin, prefix, command, term: selected, setTimeout, clearTimeout,
  });
  assert.equal(window.open, original);
  return {result: JSON.parse(JSON.stringify(result)), submitted};
}

async function main() {
  const terms = await run({command: 'terms'});
  assert.deepEqual(terms, {result: {status: 'ready', terms: [term], selected: term}, submitted: 0});
  const previousDocument = '/jsxsd/framework/xsMain_bzy.html';
  assert.deepEqual(await run({command: 'terms', documentPath: previousDocument}), {result: {status: 'waiting'}, submitted: 0});
  assert.deepEqual(await run({documentPath: previousDocument}), {result: {status: 'unsupported'}, submitted: 0});
  const populated = await run({oldFirst: true});
  assert.deepEqual(populated, {result: {status: 'results', records: [[example[3], example[2], example[1], '', '', '']]}, submitted: 1});
  assert.deepEqual(await run({origin: vpn, prefix: tunnel, action: resultPath, rows: [row(['未查询到数据'])]}), {result: {status: 'empty'}, submitted: 1});
  assert.equal((await run({rows: []})).result.status, 'unsupported');
  assert.equal((await run({body: '下一页'})).result.status, 'unsupported');
  assert.equal((await run({pathAfter: '/jsxsd/xsks/xsstk_list'})).result.status, 'unsupported');
  assert.equal((await run({destinationOrigin: 'https://unrelated.example'})).result.status, 'unsupported');
  assert.equal((await run({badTerm: true})).result.status, 'unsupported');
  assert.equal((await run({selected: '2099-2100-2'})).submitted, 0);
  assert.equal((await run({invalidButton: true})).submitted, 0);
  assert.equal((await run({action: 'https://unrelated.example'})).submitted, 0);
  const resource = await run({origin: vpn, command: 'portal', links: [vpn + tunnel + '/?wrdrecordvisit=1']});
  assert.deepEqual(resource.result, {status: 'resource', prefix: tunnel});
  assert.equal((await run({origin: vpn, command: 'portal', portalPath: '/#/login'})).result.status, 'login');
  const rejected = await run({origin: vpn, command: 'portal', links: ['https://unrelated.example' + tunnel + '/']});
  assert.equal(rejected.result.status, 'unsupported');
  console.log('Teaching exam checks passed (terms, no stale result, query route, gateway, empty and malformed results)');
}

main().catch(error => { console.error(error); process.exitCode = 1; });
