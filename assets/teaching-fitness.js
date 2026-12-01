// Function body for the school's read-only fitness results form.
const querySuffix = '/jsxsd/tncs/findTccj.do';
const resultSuffix = '/jsxsd/tncs/tccj_list.do';
const queryPath = prefix + querySuffix;
const resultPath = prefix + resultSuffix;
const tidy = node => (node?.innerText ?? node?.textContent ?? '').trim();
const compact = value => value.replace(/\s+/g, '').replace(/[（）]/g, mark => mark === '（' ? '(' : ')');
const state = status => ({status});
const signedOut = doc => !!doc.querySelector('input[type=password]') ||
  /新教务系统|CAS统一身份认证登录|统一认证扫码|用户登录/.test(doc.body?.innerText?.slice(0, 8192) ?? '');

function validTerm(value) {
  const match = value.match(/^(\d{4})-(\d{4})-[1-3]$/);
  return !!match && Number(match[2]) === Number(match[1]) + 1;
}

if (window !== window.top || location.origin !== origin) return state('unsupported');
if (signedOut(document)) return state('login');
if (location.pathname !== queryPath) return state(command === 'terms' ? 'waiting' : 'unsupported');

const form = document.getElementById('Form1');
const filter = form?.querySelector('select[name=xnxq01id]');
const frame = document.querySelector('iframe[name=fcenter]');
if (!form || !filter || !frame) return state('waiting');
const options = [...filter.options].filter(option => validTerm(option.value));
const terms = [...new Set(options.map(option => option.value))];
if (!terms.length || terms.length > 128) return state('unsupported');
if (command === 'terms') return {status: 'ready', terms, selected: filter.value};

const initialAction = form.getAttribute('action') ?? '';
if (command !== 'query' || !terms.includes(term) || form.method.toLowerCase() !== 'post' ||
    form.target !== frame.name || !['', querySuffix, queryPath, resultSuffix, resultPath].includes(initialAction)) {
  return state('unsupported');
}
const submit = form.querySelector('button#btn_query');
if (!submit || submit.form !== form || submit.type !== 'button' || tidy(submit) !== '查询' ||
    !/^\s*mycheckType\(\s*\)\s*;?\s*$/.test(submit.getAttribute('onclick') ?? '')) {
  return state('unsupported');
}
const termLabels = new Set([term, ...options.filter(option => option.value === term).map(tidy)].map(compact).filter(Boolean));

const resultFields = ['学年学期', '体测计划名称', '总成绩', '成绩等级'];
const itemNames = new Set([
  '50m跑', '女子800m跑', '男子1000m跑', '立定跳远', '仰卧起坐', '引体向上',
  '身高', '体重', '肺活量', '坐位体前屈',
]);

function parse(doc) {
  const tables = [...doc.querySelectorAll('table#dataList')];
  if (tables.length !== 1) return state('unsupported');
  const [table] = tables;
  const labels = [...(table.rows[0]?.cells ?? [])].map(tidy);
  const keys = labels.map(compact);
  const indexes = resultFields.map(field => keys.indexOf(field));
  if (indexes.some(index => index < 0) ||
      resultFields.some(field => keys.indexOf(field) !== keys.lastIndexOf(field))) {
    return state('unsupported');
  }
  if ([...doc.querySelectorAll('a,button')].some(item =>
    /^(?:下一页|上一页|末页|尾页|下页|上页)$/.test(tidy(item))) ||
    /(?:每页\s*\d+|\d+\s*\/\s*\d+\s*页)/.test(doc.body?.innerText ?? '')) {
    return state('unsupported');
  }
  const rows = [...table.rows].slice(1);
  if (rows.length === 1 && rows[0].cells.length === 1 && tidy(rows[0].cells[0]) === '未查询到数据') {
    return state('empty');
  }
  if (!rows.length || rows.length > 512) return state('unsupported');
  const items = keys.flatMap((key, index) => {
    const name = key.replace(/\([^()]+\)$/, '');
    return itemNames.has(name) ? [{name, label: labels[index], index}] : [];
  });
  if (new Set(items.map(item => item.name)).size !== items.length) return state('unsupported');

  const records = [];
  for (const row of rows) {
    if (row.cells.length !== labels.length) return state('unsupported');
    const main = indexes.map(index => tidy(row.cells[index]));
    const values = items.map(({label, index}) => [label, tidy(row.cells[index])]);
    if (!termLabels.has(compact(main[0])) || !main[1] ||
        [...main, ...values.map(([, value]) => value)].some(value => value.length > 512)) {
      return state('unsupported');
    }
    records.push([...main, Object.fromEntries(values.filter(([, value]) => value))]);
  }
  return {status: 'results', records};
}

return await new Promise(resolve => {
  const previous = frame.contentDocument;
  let timer;
  function finish(result) {
    clearTimeout(timer);
    frame.removeEventListener('load', loaded);
    resolve(result);
  }
  function loaded() {
    const doc = frame.contentDocument;
    if (!doc) return finish(state('unsupported'));
    if (doc === previous || doc.URL === 'about:blank') return;
    if (signedOut(doc)) return finish(state('login'));
    const url = new URL(doc.URL);
    if (url.origin !== origin || url.pathname !== resultPath || filter.value !== term) {
      return finish(state('unsupported'));
    }
    finish(parse(doc));
  }
  frame.addEventListener('load', loaded);
  timer = setTimeout(() => finish(state('unavailable')), 15000);
  filter.value = term;
  try {
    submit.click();
  } catch (_) {
    finish(state('unavailable'));
  }
});
