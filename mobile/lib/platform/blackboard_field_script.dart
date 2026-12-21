// Shared by the review and ungraded readers. The caller supplies doc and
// title(element), which must return only rendered text from a visible field.
const blackboardFieldScript = r'''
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
''';
