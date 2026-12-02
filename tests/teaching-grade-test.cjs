const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, '../assets/teaching-grade.js'), 'utf8');
const term = '2099-2100-1';
const nextTerm = '2099-2100-2';
const query = '/jsxsd/kscj/cjcx_query';
const list = '/jsxsd/kscj/cjcx_list';
const header = ['序号', '开课学期', '课程名称', '最终\n成绩', '原始成绩', '学分', '绩点', '考试性质', '成绩标识', '补重学期'];
const rawRow = ['1', term, '合成课程', '0', '', '3', '0.0', '正常考试', '缺考', ''];
const row = items => ({cells: items.map(innerText => ({innerText}))});

async function run({command = 'query', selected = term, pathAfter = list,
  origin = 'https://jw.bucm.edu.cn', prefix = '', rows = [rawRow], pages = [],
  brokenHeaders = false, unexpectedAction = false, foreignResult = false} = {}) {
  const select = (value, options) => ({value, options: options.map(([value, innerText]) => ({value, innerText}))});
  const termSelect = select('', [['', '全部学期'], [term, term], [nextTerm, nextTerm]]);
  const display = select('best', [['all', '显示全部成绩'], ['best', '显示最好成绩']]);
  const property = select('elective', [['', '全选'], ['elective', '选修']]);
  const nature = select('special', [['', '全选'], ['special', '特殊']]);
  let frame;
  let callback;
  let submitted = 0;
  let removed = false;
  let created = 0;
  const blank = {URL: 'about:blank'};
  const button = {
    innerText: '查询',
    getAttribute: () => unexpectedAction ? 'differentHandler()' : 'queryKscj()',
    click() {
      submitted++;
      assert.equal(form.target, frame.name);
      assert.equal(termSelect.value, selected);
      assert.equal(display.value, 'all');
      assert.equal(property.value, '');
      assert.equal(nature.value, '');
      callback();
      frame.contentDocument = {
        URL: (foreignResult ? 'https://unrelated.example' : origin) + prefix + pathAfter,
        querySelector: () => null,
        querySelectorAll: selector => selector === 'table#dataList'
          ? [{rows: [row(brokenHeaders ? header.map(x => x.replace('最终\n成绩', '其他')) : header), ...rows.map(row)]}]
          : pages.map(innerText => ({innerText})),
      };
      callback();
    },
  };
  const form = {
    target: 'fcenter', method: 'post', getAttribute: () => '',
    querySelector: selector => ({
      'button#btn_query': button, 'select[name=kksj]': termSelect,
      'select[name=xsfs]': display, 'select[name=kcsx]': property,
      'select[name=kcxz]': nature,
    })[selector],
  };
  const document = {
    getElementById: () => form,
    querySelector: () => null,
    querySelectorAll: () => [],
    body: {append(child) { frame = child; }},
    createElement() {
      created++;
      return {
        contentDocument: blank,
        addEventListener(_, listener) { callback = listener; },
        removeEventListener() { callback = null; },
        remove() { removed = true; },
      };
    },
  };
  const window = {};
  window.top = window;
  const result = await vm.runInNewContext(`(async () => {${source}\n})()`, {
    window, document, URL, location: new URL(origin + prefix + query),
    origin, prefix, command, term: selected, setTimeout, clearTimeout,
  });
  assert.equal(form.target, 'fcenter');
  assert.equal(removed, submitted === 1);
  return {result: JSON.parse(JSON.stringify(result)), submitted, created};
}

async function main() {
  assert.deepEqual(await run({command: 'terms'}), {
    result: {status: 'ready', terms: ['', term, nextTerm], selected: ''}, submitted: 0, created: 0,
  });
  assert.deepEqual(await run(), {result: {status: 'results', records: [rawRow.slice(1)]}, submitted: 1, created: 1});
  const secondRow = ['2', nextTerm, '合成课程', '', '及格', '2', '', '补考', '缓考', term];
  const all = await run({selected: '', rows: [rawRow, secondRow], origin: 'https://webvpn.bucm.edu.cn', prefix: '/https/' + 'a'.repeat(32)});
  assert.deepEqual(all.result, {status: 'results', records: [rawRow.slice(1), secondRow.slice(1)]});
  for (const options of [
    {rows: [secondRow]}, {pages: ['下一页']}, {brokenHeaders: true}, {foreignResult: true},
    {pathAfter: '/jsxsd/xsks/xsksap_list'}, {rows: []}, {unexpectedAction: true},
  ]) assert.equal((await run(options)).result.status, 'unsupported');
  assert.equal((await run({rows: [['未查询到数据']]})).result.status, 'empty');
  assert.equal((await run({selected: '2098-2099-1'})).submitted, 0);
  console.log('Teaching grade checks passed (manual form, zero, blanks, marks, term, origin and pagination)');
}

main().catch(error => { console.error(error); process.exitCode = 1; });
