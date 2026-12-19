import 'dart:async';

import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:campus_schedule/platform/blackboard_script.dart';
import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/platform/blackboard_review_script.dart';
import 'package:campus_schedule/platform/blackboard_reader.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'reader.dart';

// Run only on a separate local document before connecting to school.
Future<bool> syntheticCheck() async {
  final done = Completer<bool>();
  final view = HeadlessInAppWebView(
    initialData: InAppWebViewInitialData(data: '<html><body></body></html>'),
    initialSettings: restrictedWebViewSettings(cacheEnabled: false),
    onLoadStop: (web, _) async {
      if (done.isCompleted) return;
      final ok = await web.evaluateJavascript(source: _fixture);
      final example = await web.evaluateJavascript(source: _reviewFixture);
      final parsed = decodeBlackboardPage(example);
      if (!done.isCompleted) done.complete(ok == true && _valid(parsed));
    },
  );
  try {
    await view.run();
    return await done.future.timeout(const Duration(seconds: 15));
  } finally {
    await view.dispose();
  }
}

bool _valid(BlackboardPage page) {
  if (page is! BlackboardReview || page.questions.length != 4) return false;
  final first = page.questions.first;
  final second = page.questions[1];
  return first is BlackboardChoice &&
      first.stem == 'demo' &&
      first.options.join() == 'ABC' &&
      first.correct.single == 1 &&
      first.selected?.single == 0 &&
      first.type == BlackboardQuestionType.unknown &&
      second is BlackboardChoice &&
      second.correct.length == 2 &&
      second.correct.containsAll([0, 2]) &&
      second.selected?.length == 2 &&
      second.type == BlackboardQuestionType.multipleChoice &&
      page.questions[2] is OfficialOnly &&
      page.questions[3] is OfficialOnly;
}

const _reviewFixture =
    '''
(() => {
  if(location.protocol!=='about:'&&location.protocol!=='data:')return false;
  const parse=($reviewReader);
  const row=(label,v,flag=false)=>'<tr><td>'+label+'</td><td>'+
    (flag?'<span class="correctAnswerFlag"><img width="8" height="8" alt="正确"></span>':'')+
    '<div class="vtbegenerated">'+v+'</div></td></tr>';
  const item=(n,opts,stem='demo')=>'<li class="liItem"><h3>问题 '+n+
    (n===2?' 多选题':'')+'</h3>0 分，满分 1 分<table>'+row('',stem)+
    row('所选答案','A',true)+(n===2?row('','C',true):'')+opts+'</table></li>';
  const full=row('答案：','A')+row('','B',true)+row('','C');
  const partial='<li class="liItem"><h3>问题 1</h3>0 分，满分 1 分<table>'+row('','demo')+'</table></li>';
  const header='复查 已完成 ';
  const test=(body)=>{ document.body.innerHTML=header+'显示的结果 所有答案 正确答案'+body;
    return parse(document)[1][0]; };
  const rich=test(item(1,row('答案：','A')+row('','N<sub>2</sub>',true)+
    row('','X<sup>2−</sup>'),'2H<sub>2</sub>O<sup> </sup>'));
  if(rich[2]!=='2H₂O'||rich[5][1][0]!=='N₂'||rich[5][2][0]!=='X²⁻')return false;
  if(test(item(1,full,'X<sup>?</sup>'))[1]!=='official')return false;
  if(test(item(1,full,'多选题'))[4]!=='unknown')return false;
  const radios=full.replaceAll('<td><div','<td><input type="radio" disabled><div')
    .replace('<td><span','<td><input type="radio" disabled><span');
  if(test(item(1,radios))[4]!=='single')return false;
  if(test(item(1,radios.replaceAll('radio','checkbox')))[4]!=='multiple')return false;
  if(test(item(1,radios.replace('radio','checkbox')))[4]!=='unknown')return false;
  if(test(item(1,radios).replace('问题 1','问题 1 多选题'))[4]!=='unknown')return false;
  document.body.innerHTML=header+partial;
  if(parse(document)[1][0][1]!=='stem')return false;
  for(const prefix of ['复查 进行中',header+'一次性查看',header+'限时查看']){
    document.body.innerHTML=prefix+partial;
    if(parse(document)[0]!=='restricted')return false;
  }
  document.body.innerHTML=header+'显示的结果 所有答案 正确答案'+
    item(1,full)+item(2,row('答案:','A',true)+row('','B')+row('','C',true))+
    item(3,row('答案','A')+row('','B'))+item(4,full,'image<img alt="demo">');
  return parse(document);
})()
''';

const _fixture =
    '''
(() => {
  if (location.protocol !== 'about:' && location.protocol !== 'data:') return false;
  const read = ($reader);
  const directory=($directoryReader);
  const check = (path,expected) =>
    JSON.stringify(read(document,'/webapps/'+path)) === JSON.stringify(expected);
  const bb = 'https://bb.bucm.edu.cn/webapps/blackboard/';
  const link = '<a href="'+bb+'execute/launcher">demo</a>';
  document.body.innerHTML = link + '<div hidden>'+link+'</div>' +
    link.replace('bb.bucm.edu.cn','example.invalid');
  if (!check('portal/execute/tabs/tabAction',['courses',1])) return false;
  const rows=directory(document,'/webapps/portal/execute/tabs/tabAction');
  if(rows[0]!=='courses'||rows[1].length!==1||rows[1][0][0]!=='demo')return false;
  const school='https://bb.bucm.edu.cn/webapps/';
  const attempts='gradebook/do/student/viewAttempts';
  const graded='bb-mygrades-BBLEARN/myGrades';
  document.body.innerHTML='<div role="status">暂无成绩</div>';
  if(directory(document,'/webapps/'+graded)?.join()!=='empty,graded')return false;
  if(directory(document,'/webapps/'+attempts)!==null)return false;
  document.body.firstChild.hidden=true;
  if(directory(document,'/webapps/'+graded)!==null)return false;
  document.body.innerHTML='<div class="noData">加载中</div>';
  if(directory(document,'/webapps/'+graded)!==null)return false;
  document.body.innerHTML='<div class="graded_item_row"><a href="'+school+attempts+
    '?course_id=_1_1">unit</a></div>';
  if(directory(document,'/webapps/'+graded)[1][0][0]!=='unit')return false;
  const literal='/webapps/'+attempts+'?course_id=_1_1&method=list';
  const handler="openGrade('"+literal+"'); return false;";
  const anchor=document.querySelector('.graded_item_row a');
  anchor.removeAttribute('href');
  const checkHandler=(raw,expected)=>{
    anchor.setAttribute('onclick',raw);
    return directory(document,'/webapps/'+graded)[1][0][2]===expected;
  };
  if(!checkHandler(handler,'https://bb.bucm.edu.cn'+literal))return false;
  if(!checkHandler(handler+' more();',null)||
     !checkHandler(handler.replace(literal,'https://example.invalid'+literal),null)||
     !checkHandler(handler.replace('viewAttempts','launchAssessment.jsp'),null))return false;
  const record='<tr><td>date</td><td><a href="'+school+
    'assessment/review/review.jsp?attempt_id=_1_1">0</a></td></tr>';
  document.body.innerHTML='<table>'+record+record.replace('_1_1','_2_1')+'</table>';
  const attemptsRead=directory(document,'/webapps/'+attempts);
  if(attemptsRead[1].length!==2||attemptsRead[1][1][1]!=='0')return false;
  document.body.prepend('只能查看一次');
  if(directory(document,'/webapps/'+attempts)[0]!=='restricted')return false;
  const quiz = '<a href="'+bb+'content/launchAssessment.jsp">demo</a>';
  document.body.innerHTML = '<section id="content_listContainer"><h3>'+quiz+'</h3></section>'+quiz;
  if (!check('blackboard/content/listContent.jsp',['catalog',1])) return false;
  const catalog = directory(document,'/webapps/blackboard/content/listContent.jsp');
  if(JSON.stringify(catalog)!==JSON.stringify(['catalog',[['demo',null,null]]]))return false;
  const flag = '<span class="correctAnswerFlag"><img width="8" height="8" alt="正确"></span>';
  const row = (label,marked) => '<tr><td>'+label+'</td><td>'+(marked?flag:'')+
    '<span class="vtbegenerated">demo</span></td></tr>';
  const part = '<li class="liItem"><h3>问题 1</h3>0 分，满分 1 分<table>'+row('',false);
  const end = '</table></li>';
  const item = (a,b) => part+row('所选答案',true)+row('答案:',a)+row('',b)+row('',false)+end;
  const review = 'assessment/review/review.jsp';
  document.body.innerHTML = '复查 已完成 显示的结果 所有答案 正确答案'+
    item(true,false)+item(true,true)+item(false,false);
  if (!check(review,['review',3,1,1,0])) return false;
  document.body.innerHTML = '复查 已完成'+part+end;
  if (!check(review,['review',1,0,0,1])) return false;
  document.body.innerHTML = '复查 进行中'+item(true,true);
  return check(review,['unknown']);
})()
''';
