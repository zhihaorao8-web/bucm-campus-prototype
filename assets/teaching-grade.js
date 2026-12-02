// Function body for the school undergraduate course-grade form.
const querySuffix = '/jsxsd/kscj/cjcx_query';
const resultSuffix = '/jsxsd/kscj/cjcx_list';
const queryPath = prefix + querySuffix;
const resultPath = prefix + resultSuffix;
const tidy = node => (node?.innerText ?? node?.textContent ?? '').trim();
const compact = node => tidy(node).replace(/\s+/g, '');
const signedOut = doc => !!doc.querySelector('input[type=password]') ||
  /新教务系统|CAS统一身份认证登录|统一认证扫码|用户登录/.test(doc.body?.innerText?.slice(0, 8192) ?? '');
const state = status => ({status});
function validTerm(value) {
  const match = value.match(/^(\d{4})-(\d{4})-[1-3]$/);
  return !!match && Number(match[2]) === Number(match[1]) + 1;
}

if (window !== window.top || location.origin !== origin) return state('unsupported');
if (signedOut(document)) return state('login');
if (location.pathname !== queryPath) return state(command === 'terms' ? 'waiting' : 'unsupported');
const form = document.getElementById('kscjQueryForm');
const submit = form?.querySelector('button#btn_query');
const filter = form?.querySelector('select[name=kksj]');
const display = form?.querySelector('select[name=xsfs]');
const property = form?.querySelector('select[name=kcsx]');
const nature = form?.querySelector('select[name=kcxz]');
if (!form || !submit || !filter || !display || !property || !nature) return state('waiting');
const terms = [...new Set([...filter.options].filter(option =>
  validTerm(option.value) || (option.value === '' && compact(option) === '全部学期')
).map(option => option.value))];
const allScores = [...display.options].filter(option => compact(option) === '显示全部成绩');
if (terms.length === 0 || terms.length > 128 || allScores.length !== 1) return state('unsupported');
if (command === 'terms') return {status: 'ready', terms, selected: filter.value};

const neutral = select => [...select.options].some(option => option.value === '');
const initialAction = form.getAttribute('action') ?? '';
if (command !== 'query' || !terms.includes(term) || form.method.toLowerCase() !== 'post' ||
    !/^\s*(?:return\s+)?queryKscj\(\s*\)\s*;?\s*$/.test(submit.getAttribute('onclick') ?? '') ||
    compact(submit) !== '查询' || !neutral(property) || !neutral(nature) ||
    !['', querySuffix, queryPath, resultSuffix, resultPath].includes(initialAction)) {
  return state('unsupported');
}

const fields = ['开课学期', '课程名称', '最终成绩', '原始成绩', '学分', '绩点', '考试性质', '成绩标识', '补重学期'];
function parse(doc) {
  const tables = [...doc.querySelectorAll('table#dataList')];
  if (tables.length !== 1) return state('unsupported');
  const [table] = tables;
  const headers = [...(table.rows[0]?.cells ?? [])].map(compact);
  const indexes = fields.map(field => headers.indexOf(field));
  if (indexes.some(index => index < 0) || fields.some(field => headers.indexOf(field) !== headers.lastIndexOf(field))) {
    return state('unsupported');
  }
  if ([...doc.querySelectorAll('a,button')].some(item =>
    /^(?:下一页|上一页|末页|尾页|下页|上页)$/.test(compact(item))) ||
    /(?:每页\s*\d+|\d+\s*\/\s*\d+\s*页)/.test(doc.body?.innerText ?? '')) {
    return state('unsupported');
  }
  const rows = [...table.rows].slice(1);
  if (rows.length === 1 && rows[0].cells.length === 1 &&
      /^(?:未查询到数据|没有查询到数据|暂无数据)[。！!]?$/u.test(compact(rows[0].cells[0]))) {
    return state('empty');
  }
  if (rows.length === 0 || rows.length > 512) return state('unsupported');
  const records = [];
  for (const row of rows) {
    if (row.cells.length !== headers.length) return state('unsupported');
    const cells = indexes.map(index => tidy(row.cells[index]));
    if (!validTerm(cells[0]) || (term && cells[0] !== term) || !cells[1] ||
        cells.some(value => value.length > 512)) return state('unsupported');
    records.push(cells);
  }
  return {status: 'results', records};
}

// Only create a local result frame when the user requests a query. The school
// wrapper normally loads all grades immediately, so the adapter uses the form alone.
const initialTarget = form.target;
const target = /^[a-zA-Z][a-zA-Z0-9_-]{0,63}$/.test(initialTarget)
  ? initialTarget : 'campusGradeResult';
if ([...document.querySelectorAll('frame,iframe')].some(item => item.name === target)) {
  return state('unsupported');
}

return await new Promise(resolve => {
  const frame = document.createElement('iframe');
  frame.name = target;
  frame.hidden = true;
  let previous;
  let timer;
  function finish(result) {
    clearTimeout(timer);
    frame.removeEventListener('load', loaded);
    frame.remove();
    form.target = initialTarget;
    resolve(result);
  }
  function loaded() {
    const doc = frame.contentDocument;
    if (!doc) return finish(state('unsupported'));
    if (doc === previous || doc.URL === 'about:blank') return;
    if (signedOut(doc)) return finish(state('login'));
    const url = new URL(doc.URL);
    if (url.origin !== origin || url.pathname !== resultPath || filter.value !== term ||
        display.value !== allScores[0].value || property.value !== '' || nature.value !== '') {
      return finish(state('unsupported'));
    }
    return finish(parse(doc));
  }
  frame.addEventListener('load', loaded);
  document.body.append(frame);
  previous = frame.contentDocument;
  timer = setTimeout(() => finish(state('unavailable')), 15000);
  filter.value = term;
  property.value = '';
  nature.value = '';
  display.value = allScores[0].value;
  form.target = target;
  try {
    submit.click();
  } catch (_) {
    finish(state('unavailable'));
  }
});
