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
const term = '2099-2100-1';
const alternateTerm = '2099-2100-2';
const finalHeaders = ['序号', '考场所在校区', '考试时间', '课程名称', '考场', '主考', '备注'];
const earlyHeaders = ['序号', '学年学期', '课程编号', '课程名称', '考试周次', '考试星期',
  '考试节次', '监考教师', '考试教室', '考试时间', '考试类型'];
const earlyExample = ['1', term, '合成编号', '提前合成课', '', '', '', '甲', '示例 A', '2099-12-02 08:00-09:30', '提前考试'];
const finalExample = ['1', '示例校区', '2099-12-02 09:00-10:30', '期末合成课', '示例 B', '乙', ''];
const empty = [['未查询到数据']];
const row = texts => ({cells: texts.map(innerText => ({innerText}))});

async function run({origin = direct, prefix = '', command = 'query', requested = term,
  early = {}, finalExam = {}, links = [], portalPath = '/', documentPath = queryPath} = {}) {
  const submissions = {early: 0, finalExam: 0};
  const definitions = [
    ['early', 'ksapQueryForm', 'fcenter', '1', '提前考试', 'queryKsap()', 'xqlbmc', '/jsxsd/xsks/xsstk_list', earlyHeaders, earlyExample, early],
    ['finalExam', 'ksapQueryForm2', 'fcenter2', '3', '期末', 'queryKsap2()', 'xqlbmc2', '/jsxsd/xsks/xsksap_list', finalHeaders, finalExample, finalExam],
  ];
  const forms = {};
  const frames = {};
  for (const [kind, id, name, filterValue, filterText, handler, hidden, result, defaultHeaders, example, options] of definitions) {
    if (options.absent) continue;
    let listener;
    const available = options.terms ?? [term];
    const termFilter = {value: available[0], options: available.map(value => ({value, innerText: value}))};
    const filter = {value: '', options: [{value: filterValue, innerText: filterText}]};
    const label = {value: ''};
    const frame = {
      name, contentDocument: {URL: 'about:blank'},
      addEventListener(event, onLoad) { assert.equal(event, 'load'); listener = onLoad; },
      removeEventListener() { listener = null; },
    };
    const action = {
      innerText: '查询',
      getAttribute() { return options.badHandler ? 'differentAction()' : handler; },
      click() {
        submissions[kind]++;
        assert.equal(termFilter.value, requested);
        assert.equal(filter.value, filterValue);
        label.value = filterText;
        if (options.oldFirst) listener();
        if (options.timeout) return;
        if (options.changedFilter) termFilter.value = alternateTerm;
        frame.contentDocument = {
          URL: (options.origin ?? origin) + prefix + (options.result ?? result),
          body: {innerText: options.body ?? ''},
          querySelector() { return options.login ? {} : null; },
          querySelectorAll() { return [{rows: [row(options.headers ?? defaultHeaders), ...(options.rows ?? [example]).map(row)]}]; },
        };
        listener();
      },
    };
    forms[id] = {
      method: 'post', target: options.target ?? name,
      getAttribute() { return options.action ?? ''; },
      querySelector(selector) {
        return {
          'select[name=xnxqid]': termFilter,
          'select[name=xqlb]': filter,
          [`input[type=hidden][name=${hidden}]`]: label,
        }[selector];
      },
      querySelectorAll() { return [action]; },
    };
    frames[`iframe[name="${name}"]`] = frame;
  }

  const window = {};
  window.top = window;
  const original = () => { throw Error('Unexpected popup'); };
  window.open = original;
  const document = {
    readyState: 'complete',
    getElementById: id => forms[id],
    querySelector: selector => frames[selector] ?? null,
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
    document, window, location, URL, origin, prefix, command, term: requested,
    setTimeout: (action, _) => setTimeout(action, 15), clearTimeout,
  });
  assert.equal(window.open, original);
  return {result: JSON.parse(JSON.stringify(result)), submissions};
}

async function main() {
  const noSubmissions = {early: 0, finalExam: 0};
  assert.deepEqual(await run({command: 'terms', early: {terms: [term, alternateTerm]}}), {
    result: {status: 'ready', terms: [term, alternateTerm], selected: term}, submissions: noSubmissions,
  });
  const previousDocument = '/jsxsd/framework/xsMain_bzy.html';
  assert.deepEqual(await run({command: 'terms', documentPath: previousDocument}), {result: {status: 'waiting'}, submissions: noSubmissions});
  assert.deepEqual(await run({documentPath: previousDocument}), {result: {status: 'unsupported'}, submissions: noSubmissions});
  const earlyRecord = ['提前合成课', earlyExample[9], '', '示例 A', '甲', '', 'early'];
  const finalRecord = ['期末合成课', finalExample[2], '示例校区', '示例 B', '乙', '', 'finalExam'];
  const both = {early: 'results', finalExam: 'results'};
  assert.deepEqual(await run({early: {oldFirst: true}}), {
    result: {status: 'results', records: [earlyRecord, finalRecord], sources: both},
    submissions: {early: 1, finalExam: 1},
  });
  const late = [...earlyExample];
  late[9] = '2099年12月2日 10:01';
  const unknown = [...earlyExample];
  unknown[9] = '时间待定';
  const reordered = await run({early: {rows: [unknown, late, earlyExample]}});
  assert.deepEqual(reordered.result.records.map(row => row[1]), [earlyExample[9], finalExample[2], late[9], unknown[9]]);
  assert.deepEqual(await run({origin: vpn, prefix: tunnel, early: {rows: empty}, finalExam: {rows: empty}}), {
    result: {status: 'empty', sources: {early: 'empty', finalExam: 'empty'}},
    submissions: {early: 1, finalExam: 1},
  });
  const partial = await run({finalExam: {timeout: true}});
  assert.deepEqual(partial.result, {status: 'results', records: [earlyRecord], sources: {early: 'results', finalExam: 'unavailable'}});
  const emptyAndFailed = await run({early: {rows: empty}, finalExam: {login: true}});
  assert.deepEqual(emptyAndFailed.result, {status: 'login', sources: {early: 'empty', finalExam: 'login'}});
  for (const scenario of [{rows: []}, {body: '下一页'}, {result: '/jsxsd/xsks/xsksap_list'},
    {origin: 'https://unrelated.example'}, {changedFilter: true}, {rows: [['1', alternateTerm, ...earlyExample.slice(2)]]}]) {
    const {result} = await run({early: scenario});
    assert.deepEqual(result.records, [finalRecord]);
    assert.equal(result.sources.early, 'unsupported');
  }
  for (const scenario of [{badHandler: true}, {action: 'https://unrelated.example'}, {target: 'wrong'}, {absent: true}]) {
    assert.equal((await run({early: scenario})).submissions.early, 0);
  }
  assert.deepEqual((await run({requested: alternateTerm})).submissions, noSubmissions);
  const resource = await run({origin: vpn, command: 'portal', links: [vpn + tunnel + '/?wrdrecordvisit=1']});
  assert.deepEqual(resource.result, {status: 'resource', prefix: tunnel});
  assert.equal((await run({origin: vpn, command: 'portal', portalPath: '/#/login'})).result.status, 'login');
  const rejected = await run({origin: vpn, command: 'portal', links: ['https://unrelated.example' + tunnel + '/']});
  assert.equal(rejected.result.status, 'unsupported');
  console.log('Teaching exam checks passed (both categories, order, partial failures, schema, terms, gateway)');
}

main().catch(error => { console.error(error); process.exitCode = 1; });
