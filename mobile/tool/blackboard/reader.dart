// Counts only. This function never follows a link, reads form values or returns text.
const reader = r'''
(doc, path) => {
  const all = (root, selector) => [...root.querySelectorAll(selector)];
  const visible = e => e.getClientRects().length > 0 &&
    getComputedStyle(e).visibility === 'visible' && !e.closest('[aria-hidden=true]');
  const links = (selector, target) => all(doc, selector).filter(a =>
    visible(a) && a.origin === 'https://bb.bucm.edu.cn' &&
    !a.username && !a.password && a.pathname === target).length;
  const count = (type, n) => n ? [type, n] : ['unknown'];
  switch (path) {
    case '/webapps/portal/execute/tabs/tabAction':
      return count('courses', links('a[href]', '/webapps/blackboard/execute/launcher'));
    case '/webapps/blackboard/content/listContent.jsp':
      return count('catalog', links('#content_listContainer h3 a[href]',
        '/webapps/blackboard/content/launchAssessment.jsp'));
    case '/webapps/bb-mygrades-BBLEARN/myGrades':
      return count('graded', all(doc,'.graded_item_row').filter(visible).length);
    case '/webapps/gradebook/do/student/viewAttempts':
      return count('attempts', links('tr a[href]', '/webapps/assessment/review/review.jsp'));
    case '/webapps/assessment/review/review.jsp': break;
    default: return ['unknown'];
  }
  const text = doc.body.innerText;
  if (!/复查/.test(text) || !/已完成/.test(text) ||
      /一次性查看|只能查看一次|仅可查看一次/.test(text)) return ['unknown'];
  const questions = all(doc,'li.liItem').filter(q => visible(q) &&
    /^问题\s*\d+/.test(q.querySelector('h3')?.innerText.trim() || ''));
  if (!questions.length) return ['unknown'];
  const disclosed = /显示的结果/.test(text) && /所有答案/.test(text) && /正确答案/.test(text);
  let one = 0, many = 0, stemOnly = 0;
  for (const q of questions) {
    if (!/分，\s*满分/.test(q.innerText)) continue;
    const fields = all(q,'.vtbegenerated').filter(visible);
    if (!fields.length || fields.some(e => !e.innerText.trim() ||
        e.querySelector('img,svg,math,video,audio,iframe,object,canvas'))) continue;
    if (!disclosed && fields.length === 1 && !/答案/.test(q.innerText)) {
      stemOnly++;
      continue;
    }
    if (!disclosed) continue;
    // Selected answers may carry the same flags as the key. Only inspect
    // sibling rows beginning with the separate all-options heading.
    const anchors = all(q,'tr').filter(r => visible(r) &&
      /^答案\s*[:：]?$/.test(r.cells[0]?.innerText.trim() || ''));
    if (anchors.length !== 1) continue;
    const first = anchors[0];
    const rows = [...first.parentElement.rows];
    const opts = rows.slice(rows.indexOf(first));
    if (opts.length < 2 || opts.some((r,i) => !visible(r) ||
        (i && r.cells[0]?.innerText.trim()) ||
        r.querySelectorAll('.vtbegenerated').length !== 1 ||
        r.querySelector('.incorrectAnswerFlag') ||
        r.querySelectorAll('.correctAnswerFlag img[alt="正确"]').length > 1)) continue;
    const marked = opts.filter(r =>
      all(r,'.correctAnswerFlag img[alt="正确"]').some(visible)).length;
    if (marked === 1) one++;
    if (marked > 1 && marked <= opts.length) many++;
  }
  return ['review', questions.length, one, many, stemOnly];
}
''';

const inspectPage =
    '''
(() => {
  if (window !== top || location.origin !== 'https://bb.bucm.edu.cn' ||
      document.visibilityState !== 'visible') return ['unknown'];
  const read = ($reader);
  const result = read(document, location.pathname);
  if (result[0] !== 'unknown') return result;
  // My Blackboard can wrap My Grades in two same-origin frames.
  const counts = [];
  const visit = (doc, depth) => {
    if (!depth) return;
    for (const frame of doc.querySelectorAll('iframe')) {
      if (!frame.getClientRects().length) continue;
      const child = frame.contentDocument;
      if (!child || child.location.origin !== location.origin) continue;
      const value = read(child, child.location.pathname);
      if (value[0] !== 'unknown') counts.push(value);
      else visit(child, depth-1);
    }
  };
  visit(document, 2);
  return counts.length === 1 ? counts[0] : ['unknown'];
})()
''';
