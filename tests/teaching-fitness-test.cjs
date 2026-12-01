const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, '../assets/teaching-fitness.js'), 'utf8');
const direct = 'https://jw.bucm.edu.cn';
const vpn = 'https://webvpn.bucm.edu.cn';
const tunnel = '/https/' + 'ab'.repeat(16);
const queryPath = '/jsxsd/tncs/findTccj.do';
const resultPath = '/jsxsd/tncs/tccj_list.do';
const term = '2099-2100-1';
const headings = ['学年学期', '体测计划名称', '总成绩', '成绩等级', '50m跑（秒）', '立定跳远', '引体向上', '体重', '无关字段'];
const values = [term, '合成计划', '0', '合成等级', '0', '', '免测', '', '忽略'];
const row = values => ({cells: values.map(innerText => ({innerText}))});

async function run({command = 'query', origin = direct, prefix = '', requested = term,
  rows = [values], headers = headings, pathAfter = resultPath, badTarget = false,
  locationPath = queryPath, body = '', paginated = false, action = '', previousFirst = false,
  destinationOrigin = origin, buttonCall = 'mycheckType();', signedOut = false} = {}) {
  let submissions = 0;
  let listener;
  const filter = {value: term, options: [
    {value: '', innerText: '请选择'},
    {value: term, innerText: term},
    {value: '2099-2100-2', innerText: '合成第二学期'},
  ]};
  const frame = {
    name: 'fcenter', contentDocument: {URL: 'about:blank'},
    addEventListener(event, onLoad) { assert.equal(event, 'load'); listener = onLoad; },
    removeEventListener() { listener = null; },
  };
  const button = {
    type: 'button', innerText: '查询',
    getAttribute: () => buttonCall,
    click() {
      submissions++;
      assert.equal(filter.value, requested);
      if (previousFirst) listener();
      frame.contentDocument = {
        URL: destinationOrigin + prefix + pathAfter,
        body: {innerText: body},
        querySelector: () => signedOut ? {} : null,
        querySelectorAll: selector => selector === 'table#dataList'
          ? [{rows: [row(headers), ...rows.map(row)]}]
          : paginated ? [{innerText: '下一页'}] : [],
      };
      listener();
    },
  };
  const form = {
    method: 'post', target: badTarget ? 'elsewhere' : 'fcenter',
    getAttribute: () => action,
    querySelector: selector => selector === 'button#btn_query' ? button : filter,
  };
  button.form = form;
  const window = {};
  window.top = window;
  const document = {
    getElementById: () => form,
    querySelector: selector => selector === 'iframe[name=fcenter]' ? frame : null,
  };
  const location = new URL(origin + prefix + locationPath);
  const result = await vm.runInNewContext(`(async () => {${source}\n})()`, {
    document, window, location, URL, origin, prefix, command, term: requested, setTimeout, clearTimeout,
  });
  return {result: JSON.parse(JSON.stringify(result)), submissions};
}

async function main() {
  assert.deepEqual(await run({command: 'terms'}), {result: {
    status: 'ready', terms: [term, '2099-2100-2'], selected: term,
  }, submissions: 0});
  assert.deepEqual(await run({previousFirst: true, rows: [values, [term, '合成计划二', '', '', '', '', '', '', '']]}), {
    result: {status: 'results', records: [
      [term, '合成计划', '0', '合成等级', {'50m跑（秒）': '0', '引体向上': '免测'}],
      [term, '合成计划二', '', '', {}],
    ]}, submissions: 1,
  });
  assert.deepEqual(await run({origin: vpn, prefix: tunnel, rows: [['未查询到数据']]}), {
    result: {status: 'empty'}, submissions: 1,
  });
  const selectedByLabel = await run({requested: '2099-2100-2', rows: [['合成第二学期', ...values.slice(1)]]});
  assert.equal(selectedByLabel.result.status, 'results');
  const reordered = await run({headers: ['序号', ...headings.slice(0, 2), ...headings.slice(4), ...headings.slice(2, 4)],
    rows: [['1', ...values.slice(0, 2), ...values.slice(4), ...values.slice(2, 4)]]});
  assert.deepEqual(reordered.result.records, [[term, '合成计划', '0', '合成等级', {'50m跑（秒）': '0', '引体向上': '免测'}]]);
  for (const scenario of [{requested: ''}, {badTarget: true}, {buttonCall: 'otherAction()'},
    {action: 'https://elsewhere.example'}, {locationPath: '/jsxsd/'}]) {
    assert.deepEqual(await run(scenario), {result: {status: 'unsupported'}, submissions: 0});
  }
  for (const scenario of [{rows: []}, {rows: [['未见结果']]}, {headers: headings.slice(1)},
    {rows: [['2099-2100-2', ...values.slice(1)]]}, {paginated: true}, {body: '每页 10 行'},
    {pathAfter: '/jsxsd/elsewhere'}, {destinationOrigin: 'https://elsewhere.example'}]) {
    assert.equal((await run(scenario)).result.status, 'unsupported');
  }
  assert.equal((await run({signedOut: true})).result.status, 'login');
  console.log('Teaching fitness checks passed (manual submit, summary, units, missing items, term and source, pagination)');
}

main().catch(error => { console.error(error); process.exitCode = 1; });
