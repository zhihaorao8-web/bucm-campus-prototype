// Function body for callAsyncJavaScript. Both actions read the school's exam schedules.
const querySuffix = '/jsxsd/xsks/xsksap_query';
const queryPath = prefix + querySuffix;
const termPattern = /^(\d{4})-(\d{4})-[1-3]$/;
const tidy = node => (node?.innerText ?? node?.textContent ?? '').replace(/\s+/g, ' ').trim();
const compact = node => tidy(node).replace(/\s+/g, '');
const signedOut = doc => /新教务系统|CAS统一身份认证登录|统一认证扫码|用户登录/.test(doc.body?.innerText?.slice(0, 8192) ?? '') ||
  !!doc.querySelector('input[type=password]');
const state = status => ({status});

const definitions = [
  {
    kind: 'early', formId: 'ksapQueryForm', target: 'fcenter', filter: '1', label: '提前考试',
    action: 'queryKsap()', result: '/jsxsd/xsks/xsstk_list', hidden: 'xqlbmc',
  },
  {
    kind: 'finalExam', formId: 'ksapQueryForm2', target: 'fcenter2', filter: '3', label: '期末',
    action: 'queryKsap2()', result: '/jsxsd/xsks/xsksap_list', hidden: 'xqlbmc2',
  },
];

function validTerm(value) {
  const match = value.match(termPattern);
  return !!match && Number(match[2]) === Number(match[1]) + 1;
}

function examForm(definition) {
  const form = document.getElementById(definition.formId);
  const frame = document.querySelector(`iframe[name="${definition.target}"]`);
  const termSelect = form?.querySelector('select[name=xnxqid]');
  const category = form?.querySelector('select[name=xqlb]');
  const categoryLabel = form?.querySelector(`input[type=hidden][name=${definition.hidden}]`);
  const buttons = [...(form?.querySelectorAll('i') ?? [])].filter(icon =>
    tidy(icon) === '查询' && icon.getAttribute('onclick') === definition.action);
  if (!form || !frame || !termSelect || !category || !categoryLabel || buttons.length !== 1) return null;
  if (![...category.options].some(option =>
    option.value === definition.filter && tidy(option) === definition.label)) return null;
  const options = [...termSelect.options].filter(option => validTerm(option.value));
  if (!options.length || options.length > 128) return null;
  return {definition, form, frame, termSelect, category, categoryLabel, submit: buttons[0], options};
}

if (window !== window.top || location.origin !== origin) return state('unsupported');
if (signedOut(document)) return state('login');
if (location.pathname !== queryPath) return state(command === 'terms' ? 'waiting' : 'unsupported');

const forms = definitions.map(examForm);
if (command === 'terms') {
  const available = forms.filter(Boolean);
  if (!available.length) return state(document.readyState === 'complete' ? 'unsupported' : 'waiting');
  const terms = [...new Set(available.flatMap(form => form.options.map(option => option.value)))];
  if (terms.length > 128) return state('unsupported');
  const primary = forms[1] ?? forms[0];
  return {status: 'ready', terms, selected: primary.termSelect.value};
}
if (command !== 'query') return state('unsupported');

const finalHeaders = ['序号', '考场所在校区', '考试时间', '课程名称', '考场', '主考', '备注'];
const earlyHeaders = ['序号', '学年学期', '课程编号', '课程名称', '考试周次', '考试星期',
  '考试节次', '监考教师', '考试教室', '考试时间', '考试类型'];

function parse(doc, definition, termOption) {
  const early = definition.kind === 'early';
  const required = early ? earlyHeaders : finalHeaders;
  const matching = [...doc.querySelectorAll('table')].map(table => ({
    table, labels: [...(table.rows[0]?.cells ?? [])].map(compact),
  })).filter(({labels}) => labels.length === required.length &&
    labels.every((label, index) => label === required[index]));
  if (matching.length !== 1) return state('unsupported');
  if (/下一页|上一页|每页\s*\d|\d+\s*\/\s*\d+\s*页/.test(doc.body?.innerText ?? '')) {
    return state('unsupported');
  }
  const {table, labels} = matching[0];
  const rows = [...table.rows].slice(1);
  if (rows.length === 1 && rows[0].cells.length === 1 && compact(rows[0].cells[0]) === '未查询到数据') {
    return state('empty');
  }
  if (!rows.length || rows.length > 512) return state('unsupported');
  const records = [];
  for (const row of rows) {
    if (row.cells.length !== labels.length) return state('unsupported');
    const cells = [...row.cells].map(tidy);
    if (cells.some(value => value.length > 512)) return state('unsupported');
    const field = label => cells[labels.indexOf(label)] ?? '';
    if (!/^\d+$/.test(field('序号')) || !field('课程名称')) return state('unsupported');
    if (early) {
      const rowTerm = field('学年学期').replace(/\s+/g, '');
      if (rowTerm !== termOption.value && rowTerm !== compact(termOption)) return state('unsupported');
      records.push([field('课程名称'), field('考试时间'), '', field('考试教室'),
        field('监考教师'), '', definition.kind]);
    } else {
      records.push([field('课程名称'), field('考试时间'), field('考场所在校区'), field('考场'),
        field('主考'), field('备注'), definition.kind]);
    }
  }
  return {status: 'results', records};
}

async function query(entry) {
  if (!entry) return state('unsupported');
  const {definition, form, frame, termSelect, category, categoryLabel, submit, options} = entry;
  const [termOption] = options.filter(option => option.value === term);
  const resultPath = prefix + definition.result;
  const action = form.getAttribute('action') ?? '';
  if (!termOption || form.method.toLowerCase() !== 'post' || form.target !== frame.name ||
      !['', querySuffix, queryPath, definition.result, resultPath].includes(action)) return state('unsupported');

  return await new Promise(resolve => {
    const previous = frame.contentDocument;
    let timer;
    function finish(result) {
      clearTimeout(timer);
      frame.removeEventListener('load', loaded);
      resolve(result);
    }
    function loaded() {
      try {
        const doc = frame.contentDocument;
        if (!doc) return finish(state('unsupported'));
        if (doc === previous || doc.URL === 'about:blank') return;
        if (signedOut(doc)) return finish(state('login'));
        const url = new URL(doc.URL);
        if (url.origin !== origin || url.pathname !== resultPath || termSelect.value !== term ||
            category.value !== definition.filter || categoryLabel.value !== definition.label) {
          return finish(state('unsupported'));
        }
        finish(parse(doc, definition, termOption));
      } catch (_) {
        finish(state('unsupported'));
      }
    }
    frame.addEventListener('load', loaded);
    timer = setTimeout(() => finish(state('unavailable')), 15000);
    termSelect.value = term;
    category.value = definition.filter;
    try {
      // Call the school action so WebVPN can perform its own form URL rewriting.
      submit.click();
    } catch (_) {
      finish(state('unavailable'));
    }
  });
}

function startOf(time) {
  const match = time.match(/^(\d{4})[-/.年](\d{1,2})[-/.月](\d{1,2})(?:日)?\s*(?:\([^)]*\)\s*)?(\d{1,2})[:：](\d{2})(?=\D|$)/);
  if (!match) return Number.POSITIVE_INFINITY;
  const [year, month, day, hour, minute] = match.slice(1).map(Number);
  if (hour > 23 || minute > 59) return Number.POSITIVE_INFINITY;
  const date = new Date(Date.UTC(year, month - 1, day, hour, minute));
  return date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day
    ? date.getTime() : Number.POSITIVE_INFINITY;
}

const replies = await Promise.all(forms.map(query));
const sources = Object.fromEntries(replies.map((reply, index) => [definitions[index].kind, reply.status]));
const records = replies.flatMap(reply => reply.records ?? []);
if (records.length > 512) return state('unsupported');
if (records.length) {
  const sorted = records.map(row => ({row, start: startOf(row[1])}));
  sorted.sort((a, b) => a.start === b.start ? 0 : a.start - b.start);
  return {status: 'results', records: sorted.map(item => item.row), sources};
}
const statuses = Object.values(sources);
const status = statuses.every(value => value === 'empty') ? 'empty'
  : statuses.includes('login') ? 'login'
  : statuses.includes('unavailable') ? 'unavailable' : 'unsupported';
return {status, sources};
