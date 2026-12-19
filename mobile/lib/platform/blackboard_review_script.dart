// Only invoked for the official review document. Read rendered text, never
// page source, hidden form inputs, user identifiers or unsubmitted answers.
const reviewReader = r'''
(doc) => {
  const visible = e => e && e.getClientRects().length > 0 &&
    !e.closest('[hidden],[aria-hidden=true]') &&
    doc.defaultView.getComputedStyle(e).visibility === 'visible';
  const shown = (root, selector) => [...root.querySelectorAll(selector)].filter(visible);
  const title = e => visible(e) ? e.innerText.trim() : '';
  const header = doc.body.innerText.split(/问题\s*\d+/)[0];
  if(!/复查/.test(header) || !/已完成/.test(header) ||
      /一次性查看|只能查看一次|仅可查看一次|仅限一次|限时查看|正在进行|进行中|继续测验|重新尝试|开始测验/.test(header))
    return ['restricted'];
  const disclose = /显示的结果/.test(header) && /所有答案/.test(header) && /正确答案/.test(header);
  const items = shown(doc,'li.liItem');
  if(!items.length || items.length>500) return ['unsupported'];
  const label = row => title(row.cells[0]).replace(/[\s:：]/g,'');
  // Keep the rendered line breaks. Match text nodes to visible characters
  // before replacing indices, so repeated digits cannot shift a subscript.
  const plain = '0123456789+-−=()';
  const scriptChars = {SUB:'₀₁₂₃₄₅₆₇₈₉₊₋₋₌₍₎', SUP:'⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁻⁼⁽⁾'};
  const render = field => {
    const text=title(field);
    if(!field.querySelector('sub,sup'))return text || null;
    if(field.querySelector('sub *,sup *'))return null;
    const walker=doc.createTreeWalker(field,NodeFilter.SHOW_TEXT);
    const result=[...text];
    let i=0;
    while(walker.nextNode()){
      const node=walker.currentNode;
      const alphabet=scriptChars[node.parentElement.tagName];
      for(const c of node.data){
        if(/\s/.test(c))continue;
        while(i<result.length && /\s/.test(result[i]))i++;
        if(result[i]!==c)return null;
        if(alphabet){
          const index=plain.indexOf(c);
          if(index<0)return null;
          result[i]=alphabet[index];
        }
        i++;
      }
    }
    return i===result.length && i ? result.join('') : null;
  };
  const fieldText = field => {
    if(field.querySelector('img,svg,math,video,audio,iframe,object,canvas,table,input,select,textarea,script,style,[hidden],[aria-hidden=true]'))return null;
    if([field,...field.querySelectorAll('*')].some(e=>{
      const style=doc.defaultView.getComputedStyle(e);
      return style.backgroundImage!=='none'||style.visibility!=='visible'||
        style.display==='none'||style.opacity==='0';
    }))return null;
    return render(field);
  };
  const parse = q => {
    const heading=title(q.querySelector('h3'));
    const number=Number(heading.match(/^问题\s*(\d+)(?!\d)/)?.[1]);
    if(!number)return null;
    const fallback=[number,'official'];
    const fields=shown(q,'.vtbegenerated');
    const scores=q.innerText.match(/-?\d+(?:\.\d+)?\s*分\s*[，,]\s*满分\s*\d+(?:\.\d+)?\s*分/g);
    if(!fields.length || scores?.length!==1)return fallback;
    const stem=fieldText(fields[0]);
    if(!stem)return fallback;
    if(!disclose){
      return fields.length===1 && !shown(q,'tr').some(r=>/答案/.test(label(r))) &&
        !shown(q,'.correctAnswerFlag,.incorrectAnswerFlag').length
        ? [number,'stem',stem,scores[0]] : fallback;
    }
    // School "selected" flags report the previous response. Only rows from
    // the separate all-options heading contribute to the answer key.
    const rows=shown(q,'tr');
    const starts=rows.filter(r=>label(r)==='答案');
    if(starts.length!==1)return fallback;
    const first=starts[0];
    const group=[...first.parentElement.rows];
    const opts=group.slice(group.indexOf(first));
    if(opts.length<2 || opts.length>40)return fallback;
    const values=[];
    for(const row of opts){
      if(!visible(row) || (row!==first && label(row)) || row.querySelector('.incorrectAnswerFlag'))return fallback;
      const cells=shown(row,'.vtbegenerated');
      if(cells.length!==1 || cells[0]===fields[0])return fallback;
      const value=fieldText(cells[0]);
      const flags=[...row.querySelectorAll('.correctAnswerFlag')];
      const marks=shown(row,'.correctAnswerFlag img[alt="正确"]');
      if(!value || flags.length!==marks.length || marks.length>1 ||
         cells[0].querySelector('.correctAnswerFlag'))return fallback;
      values.push([value,marks.length===1]);
    }
    const selectedFields=fields.slice(1).filter(f=>!opts.some(r=>r.contains(f)));
    const selectedRows=rows.filter(r=>/^(?:所选|选定|选择|已选|所选择|用户选择)(?:的)?答案$/.test(label(r)));
    let selected=null;
    if(selectedRows.length===1 && selectedFields.length){
      const start=rows.indexOf(selectedRows[0]), end=rows.indexOf(first);
      const section=rows.slice(start,end);
      if(start<end && section.slice(1).every(r=>!label(r)) &&
          selectedFields.every(f=>section.some(r=>r.contains(f)))){
        const entries=selectedFields.map(fieldText);
        if(entries.every(Boolean))selected=entries;
      }
    }
    // Only accept explicit labels or a uniform control on every option.
    // A single previous selection does not imply single-choice.
    const hint=[heading,...shown(q,'.questionType,legend')
      .filter(e=>!e.closest('.vtbegenerated')).map(title)].join(' ');
    const controls=opts.map(row=>shown(row,'input[type="radio"],input[type="checkbox"],[role="radio"],[role="checkbox"]')
      .filter(e=>!e.closest('.vtbegenerated')));
    const uniform=kind=>controls.every(c=>c.length===1 &&
      (c[0].getAttribute('role') || c[0].type)===kind);
    const multiple=/多项选择题|多选题|multiple answers?\b/i.test(hint) || uniform('checkbox');
    const single=/单项选择题|单选题|single choice\b/i.test(hint) || uniform('radio');
    const kind=multiple===single ? 'unknown' : single ? 'single' : 'multiple';
    return [number,'choice',stem,scores[0],kind,values,selected];
  };
  const questions=items.map(parse);
  return questions.includes(null) ? ['unsupported'] : ['review',questions];
}
''';
