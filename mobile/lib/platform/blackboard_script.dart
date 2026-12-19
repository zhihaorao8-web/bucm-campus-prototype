import 'blackboard_review_script.dart';

// Read the visible document only. Never click, fetch, inspect form values or
// return arbitrary HTML. The caller separately checks navigation/epoch.
const directoryReader = r'''
(doc, path) => {
  const all = (root, selector) => [...root.querySelectorAll(selector)];
  const visible = e => e && e.getClientRects().length &&
    !e.closest('[hidden],[aria-hidden=true]') &&
    e.ownerDocument.defaultView.getComputedStyle(e).visibility === 'visible';
  const text = e => visible(e) ? e.innerText.trim() : '';
  const target = (a, end) => visible(a) &&
    a.origin === 'https://bb.bucm.edu.cn' && !a.username && !a.password &&
    a.pathname === '/webapps/'+end;
  const list = (type, rows) => {
    if (!rows.length) {
      // No rows alone can mean a delayed iframe. Require an explicit, visible
      // empty message for the matching list before surfacing a zero count.
      const empty = {
        courses: /^(?:暂无课程|没有可用的课程)[。.]?$/,
        graded: /^(?:暂无成绩|没有已评分的项目)[。.]?$/,
        attempts: /^(?:暂无尝试记录|没有已提交的尝试)[。.]?$/
      }[type];
      const messages = all(doc,'.noItems,.noData,[role="status"]').filter(visible);
      return empty && messages.some(e => empty.test(text(e))) ? ['empty',type] : null;
    }
    if (rows.length > 1000 || rows.some(r => !r[0] || r[0].length>1024))
      return ['unsupported'];
    return [type,rows];
  };
  const link = (a, detail) => [text(a), detail || null, a.href];
  switch (path) {
    case '/webapps/blackboard/content/listContent.jsp': {
      // Titles are not evidence of attempt status. Never return launch URLs.
      const rows = all(doc,'#content_listContainer h3 a[href]').filter(a =>
        target(a,'blackboard/content/launchAssessment.jsp'));
      return list('catalog',rows.map(a=>[text(a),null,null]));
    }
    case '/webapps/portal/execute/tabs/tabAction':
      return list('courses', all(doc,'a[href]').filter(a =>
        target(a,'blackboard/execute/launcher')).map(a=>link(a)));
    case '/webapps/bb-mygrades-BBLEARN/myGrades': {
      // Some themes omit href. Accept only a single literal viewAttempts
      // argument followed by "return false". Never invoke the handler.
      const attempts = a => {
        if(a.hasAttribute('href')){
          return target(a,'gradebook/do/student/viewAttempts') ? a.href : null;
        }
        const raw=(a.getAttribute('onclick')||'').trim();
        const match=/^(?:javascript:\s*)?(?:[a-zA-Z_$][\w$]*\.)*[a-zA-Z_$][\w$]*\s*\(\s*'(\/webapps\/gradebook\/do\/student\/viewAttempts\?[A-Za-z0-9_=&.%-]+)'\s*\)\s*;\s*return\s+false\s*;?$/i.exec(raw);
        return match ? new URL(match[1],'https://bb.bucm.edu.cn').href : null;
      };
      const rows=all(doc,'.graded_item_row').filter(visible);
      return list('graded', rows.map(row=>{
        const anchors = all(row,'a[href],a[onclick]').filter(visible);
        const links = anchors.filter(a=>attempts(a));
        const title = links.length===1 ? links[0] :
          row.querySelector('.cell.gradable, .gradable, .itemTitle') ||
          (anchors.length===1 ? anchors[0] : null);
        return [text(title),null,links.length===1 ? attempts(links[0]) : null];
      }));
    }
    case '/webapps/gradebook/do/student/viewAttempts': {
      if (/仅可查看一次|只能查看一次|一次性查看|仅限一次|限时查看|重新尝试|开始测验|继续测验/.test(doc.body.innerText))
        return ['restricted'];
      const links = all(doc,'tr a[href]').filter(a=>target(a,'assessment/review/review.jsp'));
      return list('attempts',links.map(a=>{
        const cells=[...a.closest('tr').cells].filter(c=>visible(c)&&!c.contains(a));
        const dates=cells.map(text).filter(Boolean);
        return [dates[0] || '', dates.slice(1).concat(text(a)).join('\n'), a.href];
      }));
    }
    default: return null;
  }
}
''';

const blackboardScript =
    '''
(() => {
  const readDirectory = ($directoryReader);
  const readReview = ($reviewReader);
  const origin='https://bb.bucm.edu.cn';
  if (window!==top || location.origin!==origin ||
      document.visibilityState!=='visible') return ['restricted'];
  const results=[];
  const visit=(doc, depth)=>{
    if(!doc?.body || doc.location.origin!==origin || doc.readyState!=='complete') return;
    const path=doc.location.pathname;
    const value=path==='/webapps/assessment/review/review.jsp'
      ? readReview(doc) : readDirectory(doc,path);
    if(value) results.push(value);
    if(depth) for(const f of doc.querySelectorAll('iframe')){
      if(!f.getClientRects().length || f.closest('[hidden],[aria-hidden=true]') ||
         doc.defaultView.getComputedStyle(f).visibility!=='visible') continue;
      visit(f.contentDocument,depth-1);
    }
  };
  visit(document,2);
  if(results.length>1) return ['unsupported'];
  if(!results.length) return ['pending'];
  return JSON.stringify(results[0]).length<=1000000 ? results[0] : ['unsupported'];
})()
''';
