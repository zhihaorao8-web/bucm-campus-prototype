// Function body for callAsyncJavaScript. Only the school's read-only final exam form is submitted.
const finals = '3';
const querySuffix = '/jsxsd/xsks/xsksap_query';
const resultSuffix = '/jsxsd/xsks/xsksap_list';
const queryPath = prefix + querySuffix;
const resultPath = prefix + resultSuffix;
const termPattern = /^(\d{4})-(\d{4})-[1-3]$/;
const tidy = node => (node?.innerText ?? node?.textContent ?? '').replace(/\s+/g, ' ').trim();
const signedOut = doc => /新教务系统|CAS统一身份认证登录|统一认证扫码|用户登录/.test(doc.body?.innerText?.slice(0, 8192) ?? '') ||
  !!doc.querySelector('input[type=password]');
const state = status => ({status});

if (window !== window.top || location.origin !== origin) return state('unsupported');
if (signedOut(document)) return state('login');

if (command === 'portal') {
  if (origin !== 'https://webvpn.bucm.edu.cn' || prefix ||
      !/^(?:\/|\/(?:[a-z0-9_-]+\/)?portal\/?)$/i.test(location.pathname)) return state('unsupported');
  if (/^#\/?login(?:[/?]|$)/i.test(location.hash)) return state('login');
  const matches = [...document.querySelectorAll('a')].filter(a =>
    tidy(a.querySelector('h2')) === '本科教务系统' && a.getClientRects().length);
  if (!matches.length) return state('waiting');
  const roots = new Set();
  function capture(value) {
    const url = new URL(value, location.href);
    const webvpn = /^\/https\/[a-f\d]{24,128}\/(?:jsxsd\/(?:framework\/xsMain_bzy\.html)?)?$/i;
    if (url.origin !== origin || url.username || url.password || !webvpn.test(url.pathname)) return;
    roots.add(url.pathname.split('/').slice(0, 3).join('/'));
  }
  const link = matches[0];
  if (link.protocol === 'javascript:') {
    // The portal's card opens its current resource using window.open.
    const original = window.open;
    try {
      window.open = value => { capture(value); return null; };
      link.click();
    } finally {
      window.open = original;
    }
  } else {
    capture(link.href);
  }
  if (roots.size !== 1) return state('unsupported');
  return {status: 'resource', prefix: [...roots][0]};
}

if (location.pathname !== queryPath) return state(command === 'terms' ? 'waiting' : 'unsupported');
const form = document.getElementById('ksapQueryForm2');
const frame = document.querySelector('iframe[name="fcenter2"]');
const termSelect = form?.querySelector('select[name=xnxqid]');
const category = form?.querySelector('select[name=xqlb]');
const categoryLabel = form?.querySelector('input[type=hidden][name=xqlbmc2]');
const buttons = [...(form?.querySelectorAll('i') ?? [])].filter(icon =>
  tidy(icon) === '查询' && icon.getAttribute('onclick') === 'queryKsap2()');
if (!form || !frame || !termSelect || !category || !categoryLabel || buttons.length !== 1) {
  return state('waiting');
}
const [submit] = buttons;
const terms = [...new Set([...termSelect.options].map(option => option.value).filter(value => {
  const match = value.match(termPattern);
  return match && Number(match[2]) === Number(match[1]) + 1;
}))];
if (!terms.length || terms.length > 128 || ![...category.options].some(option =>
  option.value === finals && tidy(option) === '期末')) return state('unsupported');
if (command === 'terms') return {status: 'ready', terms, selected: termSelect.value};
if (command !== 'query' || !terms.includes(term) || form.method.toLowerCase() !== 'post' ||
    form.target !== frame.name) {
  return state('unsupported');
}
const previousAction = form.getAttribute('action') ?? '';
if (!['', querySuffix, resultSuffix, queryPath, resultPath].includes(previousAction)) return state('unsupported');

const expected = ['序号', '考场所在校区', '考试时间', '课程名称', '考场', '主考', '备注'];
const parse = doc => {
  const tables = [...doc.querySelectorAll('table')].filter(table => {
    const labels = [...(table.rows[0]?.cells ?? [])].map(tidy);
    return labels.length === expected.length && labels.every((label, i) => label === expected[i]);
  });
  if (tables.length !== 1) return state('unsupported');
  const rows = [...tables[0].rows].slice(1);
  if (rows.length === 1 && rows[0].cells.length === 1 && tidy(rows[0].cells[0]) === '未查询到数据') {
    return state('empty');
  }
  if (!rows.length || rows.length > 512 || /下一页|上一页|每页\s*\d/.test(doc.body?.innerText ?? '')) {
    return state('unsupported');
  }
  const records = [];
  for (const row of rows) {
    if (row.cells.length !== expected.length) return state('unsupported');
    const cells = [...row.cells].map(tidy);
    if (!/^\d+$/.test(cells[0]) || !cells[3] || cells.some(value => value.length > 512)) {
      return state('unsupported');
    }
    records.push([cells[3], cells[2], cells[1], cells[4], cells[5], cells[6]]);
  }
  return {status: 'results', records};
};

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
    if (url.origin !== origin || url.pathname !== resultPath || termSelect.value !== term ||
        category.value !== finals || categoryLabel.value !== '期末') return finish(state('unsupported'));
    return finish(parse(doc));
  }
  frame.addEventListener('load', loaded);
  timer = setTimeout(() => finish(state('unavailable')), 15000);
  termSelect.value = term;
  category.value = finals;
  try {
    // Use the observed official action. The WebVPN rewrites school form URLs
    // through its own wrapper, so assigning a gateway URL here is not equivalent.
    submit.click();
  } catch (_) {
    finish(state('unavailable'));
  }
});
