import 'package:campus_schedule/domain/blackboard_attempt.dart';
import 'package:campus_schedule/platform/blackboard_attempt_reader.dart';
import 'package:campus_schedule/platform/blackboard_attempt_script.dart';

import 'attempt_fixture.dart';

/// Called only on the local catalog, before any navigation in the first trial.
/// Test DOM construction and observation are outside the read-only function.
const attemptReadFixture =
    '''
(() => {
  if (location.href !== '$fixtureOrigin/catalog') return null;
  const parse = ($attemptReader);
'''
    r'''
  const root=document.createElement('section');
  document.body.appendChild(root);
  try {
    const item=(n, stem='题干'+n) => {
      let rows='';
      for(let i=1;i<=5;i++){
        const id='c'+n+'_'+i;
        rows+='<tr><td><input type="radio" name="g'+n+'" id="'+id+'" '+
          'value="private" '+(i===3?'checked':'')+'></td><td>'+
          '<label class="labels" for="'+id+'">选项'+n+'-'+i+'</label></td></tr>';
      }
      return '<div class="takeQuestionDiv"><h3 class="steptitle">问题 '+n+'</h3>'+
        '<fieldset><legend class="legend-visible">'+stem+'</legend>'+
        '<input type="hidden" value="private">'+
        '<table class="multiple-choice-table">'+rows+'</table></fieldset></div>';
    };
    const list=(count)=>Array.from({length:count},(_,i)=>item(i+1)).join('');
    let touched=false;
    for(const event of ['input','change','click','submit'])
      root.addEventListener(event,()=>{ touched=true; },true);
    const read=html=>{
      root.innerHTML=html;
      for (const input of root.querySelectorAll('input')) {
        for(const key of ['checked','value']) {
          Object.defineProperty(input,key,{
            get(){ touched=true; }, set(){ touched=true; }
          });
        }
      }
      const observer=new MutationObserver(()=>{});
      observer.observe(root,{subtree:true,attributes:true,childList:true,characterData:true});
      const data=parse(document);
      if(observer.takeRecords().length) touched=true;
      observer.disconnect();
      return data;
    };
    const normal=read(list(30)+'<div hidden>'+item(31)+'</div>'+
        '<button>下一页</button>');
    const mixed=read(
      item(11,'H<sub>2</sub>O')+
      item(12,'题干<img alt="fixture">')+
      item(13).replace('type="radio"','type="checkbox"')+
      item(14).replace('for="c14_1"','for="c14_2"')+
      item(15).replace('选项15-2','选项15-1')+
      item(16).replace('<tr>','<tr hidden>')+
      item(17).replace('class="labels"','class="missing"')+
      item(18).replace('name="g18"','name="different"')+
      item(19).replace('问题 19','未知')+
      item(20,'题干<span style="opacity:0">private</span>')+
      item(21).replaceAll('name="g21"','name="g22"')+
      item(22)+item(23).replace('选项23-1','X<sup>2</sup>'));
    const wrapper=item(31).replace('<label class="labels"', '<div class="labels"><label')
      .replace('</label>', '</label></div>');
    const wrapped=read(wrapper);
    const invalid=read(
      wrapper.replace('for="c31_1"', 'for="missing"')+
      item(32).replace('<fieldset>', '<div class="questionType">多选题</div><fieldset>')+
      item(33).replace('<fieldset>', '<svg></svg><fieldset>')+
      item(34).replace('type="radio"', 'disabled type="radio"'));
    const empty=read('<div>fixture</div>');
    return [normal,mixed,wrapped,invalid,empty,touched];
  } finally { root.remove(); }
})()
''';

bool validAttemptFixture(Object? result) {
  if (result case [
    final normal,
    final mixed,
    final wrapped,
    final invalid,
    null,
    false,
  ]) {
    final skipped = decodeBlackboardAttempt(invalid);
    final valid = decodeBlackboardAttempt(wrapped);
    if (skipped == null ||
        skipped.items.length != 4 ||
        skipped.canPractice ||
        valid == null ||
        valid.playable.length != 1 ||
        valid.playable.single.number != 31) {
      return false;
    }
    final page = decodeBlackboardAttempt(normal);
    if (page == null || page.items.length != 30) return false;
    for (var n = 1; n <= 30; n++) {
      final item = page.items[n - 1];
      if (item is! AttemptSingleChoice ||
          item.number != n ||
          item.stem != '题干$n' ||
          item.options.length != 5) {
        return false;
      }
      for (var i = 1; i <= 5; i++) {
        if (item.options[i - 1] != '选项$n-$i') return false;
      }
    }
    final other = decodeBlackboardAttempt(mixed);
    if (other == null ||
        other.items.length != 13 ||
        other.playable.length != 2 ||
        other.playable.first.stem != 'H₂O' ||
        other.playable.last.options.first != 'X²') {
      return false;
    }
    const expected = [
      AttemptSkip.media,
      AttemptSkip.unsupported,
      AttemptSkip.ambiguous,
      AttemptSkip.ambiguous,
      AttemptSkip.incomplete,
      AttemptSkip.ambiguous,
      AttemptSkip.ambiguous,
      AttemptSkip.numbering,
      AttemptSkip.incomplete,
      AttemptSkip.ambiguous,
      AttemptSkip.ambiguous,
    ];
    for (var i = 0; i < expected.length; i++) {
      final row = other.items[i + 1];
      if (row is! AttemptSkipped ||
          row.reason != expected[i] ||
          row.number != (i == 7 ? null : i + 12)) {
        return false;
      }
    }
    return other.items.first.number == 11 && other.items.last.number == 23;
  }
  return false;
}
