import 'dart:async';

import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:campus_schedule/platform/blackboard_script.dart';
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
      if (!done.isCompleted) done.complete(ok == true);
    },
  );
  try {
    await view.run();
    return await done.future.timeout(const Duration(seconds: 15));
  } finally {
    await view.dispose();
  }
}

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
  document.body.innerHTML='<div class="graded_item_row"><a href="'+school+attempts+
    '?course_id=_1_1">unit</a></div>';
  if(directory(document,'/webapps/'+graded)[1][0][0]!=='unit')return false;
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
