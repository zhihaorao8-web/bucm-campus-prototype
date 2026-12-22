import 'blackboard_attempt_reader.dart';
import 'blackboard_field_script.dart';

/// Pure extraction from one already-authorized, foreground document. This
/// function never navigates, enumerates frames or decides if entry is safe.
/// The regular directory/review script intentionally does not include it.
const attemptReader =
    '''
(doc) => {
  const maxRows = $attemptRowLimit, maxOptions = $attemptOptionLimit;
  const maxField = $attemptFieldLimit, maxPayload = $attemptPayloadLimit;
  $blackboardFieldScript
'''
    r'''
  if (doc !== document || window !== top || !doc.body ||
      doc.visibilityState !== 'visible' || doc.readyState !== 'complete') return null;
  const all = (root, selector) => Array.from(root.querySelectorAll(selector));
  const visible = e => {
    if (!e || !e.getClientRects().length || e.closest('[hidden],[aria-hidden="true" i]'))
      return false;
    for (let p=e; p; p=p.parentElement) {
      const style=doc.defaultView.getComputedStyle(p);
      if (style.visibility!=='visible' || style.display==='none' ||
          style.opacity==='0' || style.contentVisibility==='hidden') return false;
    }
    return true;
  };
  const title = e => visible(e) ? e.innerText.trim() : '';
  const one = (root, selector) => {
    const nodes=root.querySelectorAll(selector);
    return nodes.length===1 && visible(nodes[0]) ? nodes[0] : null;
  };
  const items = all(doc,'.takeQuestionDiv').filter(visible);
  if (!items.length || items.length>maxRows) return null;
  const media='img,svg,math,video,audio,iframe,object,embed,canvas,picture,input[type=image i]';
  const controls='input:not([type=hidden i],[type=button i],[type=submit i]),select,textarea,[contenteditable=true],[role=checkbox],[role=radio]';
  // Compare group membership locally only. Never read values or selection
  // state, and never send group names, labels' target IDs or inputs to Dart.
  const owners=new Map(), shared=new Set();
  for (const q of items) {
    for (const radio of all(q,'input[type=radio i]')) {
      const group=radio.name;
      if (!group) continue;
      if (owners.has(group) && owners.get(group)!==q) shared.add(group);
      owners.set(group,q);
    }
  }
  // Some numbered tables have a native label instead of a .labels wrapper.
  // Never infer association from proximity or use the marker as answer text.
  const numberedLabel = (row, input, index) => {
    if (!input || row.cells.length!==3 || index>=26) return null;
    const [control, marker, content]=row.cells;
    if (!control.matches('td.multiple-option-row') ||
        !control.contains(input) || title(control) ||
        !input.matches('input.multiple-choice-question[type=radio i]') ||
        !marker.matches('td.multiple-choice-numbering.multiple-option-row') ||
        title(marker)!==String.fromCharCode(65+index)+'.' ||
        !content.matches('td')) return null;
    const label=one(content,':scope > div.vtbegenerated.inlineVtbegenerated > label[for]');
    return label && label.control===input && input.labels.length===1 &&
      input.labels[0]===label && title(label)===title(content) ? label : null;
  };
  const parse = q => {
    const heading = one(q,'h3.steptitle');
    const match = title(heading).match(/^问题\s*([1-9]\d{0,5})(?:\s*(?:单选题|单项选择题))?$/);
    if (!match) return [null,'numbering'];
    const n=Number(match[1]);
    if (q.querySelector('.takeQuestionDiv,.correctAnswerFlag,.incorrectAnswerFlag') ||
        q.parentElement.closest('.takeQuestionDiv')) return [n,'ambiguous'];
    const field=one(q,'fieldset');
    if (!field) return [n,'incomplete'];
    if (q.querySelector(media)) return [n,'media'];
    if (all(q,'.questionType').some(e=>visible(e) &&
        !/^(?:单选题|单项选择题|single choice)$/i.test(title(e)))) return [n,'unsupported'];
    const legend=one(field,'legend.legend-visible');
    const table=one(field,'table.multiple-choice-table');
    if (!legend || !table || field.querySelectorAll('legend').length!==1 ||
        field.querySelectorAll('table').length!==1) return [n,'incomplete'];
    const stem=fieldText(legend);
    if (!stem || stem.length>maxField) return [n,'incomplete'];
    const rows=Array.from(table.rows);
    if (rows.length<2 || rows.length>maxOptions) return [n,'incomplete'];
    const marked=q.querySelectorAll('.labels').length;
    if (q.querySelectorAll(controls).length!==rows.length ||
        (marked || q.querySelectorAll('label').length)!==rows.length)
      return [n,'ambiguous'];
    const options=[];
    let group;
    for (const row of rows) {
      const input=one(row,controls);
      const label=marked ? one(row,'.labels') : numberedLabel(row,input,options.length);
      if (!marked && !label) return [n,'ambiguous'];
      if (!visible(row) || !input || !label) return [n,'incomplete'];
      if (input.tagName!=='INPUT' || input.type!=='radio' ||
          input.matches(':disabled')) return [n,'unsupported'];
      if (!input.name || shared.has(input.name) ||
          (group!==undefined && group!==input.name)) return [n,'ambiguous'];
      group=input.name;
      const owner=label.closest('label');
      const nested=label.querySelectorAll('label');
      if ((owner && owner.control!==input) || nested.length>1 ||
          (nested.length && (owner || nested[0].control!==input)) ||
          input.labels.length>1 ||
          Array.from(input.labels).some(e=>!e.contains(label) && !label.contains(e)))
        return [n,'ambiguous'];
      const text=fieldText(label);
      if (!text || text.length>maxField) return [n,'incomplete'];
      options.push(text);
    }
    return [n,'radio',stem,options];
  };
  const result=[];
  let size=12;
  for (const q of items) {
    const row=parse(q);
    size+=JSON.stringify(row).length+1;
    if (size>maxPayload) return null;
    result.push(row);
  }
  return ['attempt',result];
}
''';
