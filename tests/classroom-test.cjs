const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const source = fs.readFileSync(require('node:path').join(__dirname, '../assets/classroom.js'), 'utf8');
const row = {id:'synthetic-course', name:'合成课程', teacherName:'合成教师', course_num:'S001', className:'合成班', xq_code:'2030203101', token:'DO_NOT_EXPORT'};
function run(component, command = {action:'snapshot'}, extra={}) {
  const context = {location:{protocol:'https:',port:'',hostname:'qhz.bucm.edu.cn',pathname:'/coursePlatform/'}, document:{querySelector:selector=>selector === '#app' ? {__vue__:component} : null, querySelectorAll:()=>[]}, window:{},sessionStorage:{setItem(){}}, ...extra};
  return JSON.parse(vm.runInNewContext(source.replace('__CLASSROOM_COMMAND__',JSON.stringify(command)),context));
}
const catalog = {courseList:[row],xqCode:row.xq_code,seeCourseDetail(v){this.selected=v.id;}};
catalog.$store={commit(key,value){assert.equal(key,'user/SET_COURSEINFO');catalog.selected=value.id;}};
catalog.$router={push(path){catalog.route=path;}};
const result=run(catalog);
assert.equal(result.state,'catalog');
assert.equal(result.semester,'2030-2031-1');
assert.equal(result.courses[0].teacher,'合成教师');
assert.equal(JSON.stringify(result).includes('DO_NOT_EXPORT'),false);
run(catalog,{action:'choose',id:row.id,semester:'2030-2031-1'});
assert.equal(catalog.selected,row.id);
assert.equal(run(catalog,{action:'choose',id:row.id,semester:'2031-2032-1'}).state,'missing');
assert.equal(run(catalog,{}, {location:{protocol:'https:',port:'',hostname:'qhz.bucm.edu.cn.evil.test',pathname:'/coursePlatform/'}}).state,'navigate');
assert.equal(run(catalog,{}, {location:{protocol:'https:',port:'',hostname:'webvpn.bucm.edu.cn',pathname:'/https/other/coursePlatform/'}}).state,'navigate');
for (const [notice,state] of [['请重新登录','authentication'],['无权限','forbidden'],['网络请求失败','error']]) {
  assert.equal(run(catalog,{}, {document:{querySelector:()=>({__vue__:catalog}),querySelectorAll:()=>[{innerText:notice}]}}).state,state);
}
function noticeContext(notice) {
  return {
    document: {
      body: {innerText: ''},
      querySelector: selector => selector === '#app' ? {__vue__: catalog} : null,
      querySelectorAll: selector => selector.includes('error') ? [{innerText: notice}] : [],
    },
  };
}
for (const notice of ['身份失效', '会话已过期', '登录状态已失效，请重新登录']) {
  assert.equal(run(catalog, {}, noticeContext(notice)).state, 'authentication');
}
// Ordinary error notices that merely contain “登录” are not login challenges.
for (const [notice, state] of [
  ['登录请求失败', 'error'],
  ['登录超时', 'error'],
  ['登录人数较多，请稍后再试', 'error'],
  ['登录后无权限', 'forbidden'],
]) {
  assert.equal(run(catalog, {}, noticeContext(notice)).state, state);
}
// A single-page login challenge inside the trusted classroom document.
const spaLogin = run(null, {action: 'snapshot'}, {
  location: {
    protocol: 'https:', port: '', hostname: 'qhz.bucm.edu.cn',
    pathname: '/coursePlatform/', hash: '#/login?service=synthetic',
    href: 'https://qhz.bucm.edu.cn/coursePlatform/#/login?service=synthetic',
  },
  document: {
    title: '统一身份认证',
    body: {innerText: 'CAS统一身份认证登录 统一认证扫码 账号登录 手机号登录 企业微信扫码'},
    querySelector: selector => selector === 'input[type="password"]'
      ? {} : selector === '#app' ? {__vue__: null} : null,
    querySelectorAll: () => [],
  },
  window: {}, sessionStorage: {setItem() {}},
});
assert.equal(spaLogin.state, 'authentication');
// The same official login markers are recognized on a trusted 200 HTML page
// even when the SPA route itself is not a login hash.
const loginForm = run(null, {action: 'snapshot'}, {
  location: {
    protocol: 'https:', port: '', hostname: 'qhz.bucm.edu.cn',
    pathname: '/coursePlatform/', hash: '#/courseCenter/index',
    href: 'https://qhz.bucm.edu.cn/coursePlatform/#/courseCenter/index',
  },
  document: {
    title: '统一身份认证',
    body: {innerText: '统一身份认证 账号登录 手机号登录 企业微信扫码'},
    querySelector: selector => selector === 'input[type="password"]'
      ? {} : selector === '#app' ? {__vue__: null} : null,
    querySelectorAll: () => [],
  },
  window: {}, sessionStorage: {setItem() {}},
});
assert.equal(loginForm.state, 'authentication');
// A generic SPA shell containing ordinary “登录” copy is not a challenge.
const spaShell = run(null, {action: 'snapshot'}, {
  location: {
    protocol: 'https:', port: '', hostname: 'qhz.bucm.edu.cn',
    pathname: '/coursePlatform/', hash: '#/courseCenter/index',
    href: 'https://qhz.bucm.edu.cn/coursePlatform/#/courseCenter/index',
  },
  document: {
    title: '课程平台',
    body: {innerText: '课程平台加载中，请登录后使用更多功能'},
    querySelector: selector => selector === '#app' ? {__vue__: null} : null,
    querySelectorAll: () => [],
  },
  window: {}, sessionStorage: {setItem() {}},
});
assert.notEqual(spaShell.state, 'authentication');
assert.equal(spaShell.state, 'loading');
const published={rpId:'synthetic-video',rpName:'2030-09-02 08:30–10:00',date_time:'2030-09-02',roomName:'合成教室',shareType:1};
const videos={paramsData:row,tableData:[published,{...published,rpId:'private',shareType:2}],page:1,pageSize:10,total:20,handleCurrentChange(n){this.page=n;},seeDetail(i,v){this.played=v.rpId;}};
videos.$router={push(route){videos.played=route.query.rpId;assert.equal(route.path,'/videoDetailInNewWindowXS');}};
assert.equal(run(videos).records[1].published,false);
const play = {action:'play',id:'synthetic-video',courseId:row.id,semester:'2030-2031-1',page:1};
assert.equal(run(videos,{...play,id:'private'}).state,'missing');
assert.equal(run(videos,{...play,courseId:'same-name-other-source'}).state,'missing');
assert.equal(run(videos,{...play,semester:'2030-2031-2'}).state,'missing');
assert.equal(run(videos,{...play,page:2}).state,'missing');
assert.equal(run(videos,play,{window:{__campusClassroomPending:{ref:videos.tableData}}}).state,'missing');
assert.equal(videos.played,undefined);
run(videos,play);
assert.equal(videos.played,'synthetic-video');
assert.equal(run(videos,{action:'page',page:3}).state,'missing');
const pending={ref:videos.tableData};
assert.equal(run(videos,{}, {window:{__campusClassroomPending:pending}}).state,'loading');
assert.equal(run(null).state,'loading');
assert.equal(run({$children:[]}).state,'loading');
console.log('Classroom synthetic DOM checks passed; no school session used.');

const proxyError = {location:{protocol:'https:',port:'',hostname:'webvpn.bucm.edu.cn',pathname:'/http/synthetic/cc/'},
 document:{body:{innerText:'该网站无法访问 错误代码 CONNECTION_FAILED synthetic-private'},querySelector:()=>null,querySelectorAll:()=>[]}};
const proxyResult=run(null,{action:'snapshot'},proxyError);
assert.equal(proxyResult.state,'serviceUnavailable');
assert(!JSON.stringify(proxyResult).includes('synthetic-private'));
