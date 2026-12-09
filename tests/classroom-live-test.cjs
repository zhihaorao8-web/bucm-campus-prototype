'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const source = fs.readFileSync(path.join(__dirname, '../assets/classroom-live.js'), 'utf8');
const center = 'https://qhz.bucm.edu.cn/coursePlatform/#/courseCenter/index';
const slot = {
  timetableId: 'lesson-test', courseCode: 'course-code-test', schoolCourseId: 'course-test',
  roomId: 'room-test', term: '202620271', begin: '10:00', end: '11:00',
};
const table = {
  id: slot.timetableId, courseCode: slot.courseCode, courseId: slot.schoolCourseId,
  roomId: slot.roomId, xqCode: slot.term, courseName: '合成示例',
  beginTime: '10:00:00', endTime: '11:00:00', flag: 1,
};
const live = 'https://qxkt3.bucm.edu.cn/live/synthetic/index.m3u8';
async function run({action = 'prepare', permitted = true, row = table,
    address = center, stream = live, mark = {waterMark: 0}, framed = false} = {}) {
  const seen = [];
  const client = async ({url, method, data}) => {
    seen.push(url);
    assert.equal(method, 'post');
    if (url.endsWith('getStudentLivePermission')) return {livePermission: permitted};
    if (url.endsWith('getTimeTable')) {
      assert.equal(data.date, '2026-01-05');
      return [row];
    }
    if (url.endsWith('queryVideoInfo')) {
      assert.equal(data.get('courseId'), slot.courseCode);
      assert.equal(data.get('dormId'), slot.roomId);
      assert.equal(data.get('timetableId'), slot.timetableId);
      return {result: {timetableId: slot.timetableId, courseId: slot.schoolCourseId,
        dormId: slot.roomId, liveMap: {teacherMainStream: stream, ignored: 'synthetic'}}};
    }
    if (url.endsWith('getWaterMarkStatus')) return mark;
    assert.fail('unexpected endpoint');
  };
  const requireModule = () => ({a: client});
  requireModule.m = {b775: true};
  const webpackJsonp = [];
  webpackJsonp.push = ([, modules]) => Object.values(modules)[0](null, null, requireModule);
  const window = {webpackJsonp};
  window.top = framed ? {} : window;
  const result = await vm.runInNewContext(
    '(async () => {' + source.replace('__CLASSROOM_LIVE_COMMAND__',
      JSON.stringify({action, date: '2026-01-05', slot})) + '})()',
    {window, location: new URL(address), URL, FormData},
  );
  return [JSON.parse(result), seen];
}
(async () => {
  assert.deepEqual((await run())[0], {
    state: 'ready', sources: [{kind: 'teacher', url: live}],
    watermark: {enabled: false, text: ''},
  });
  assert.equal((await run({action: 'list'}))[0].slots[0].begin, '10:00');
  assert.equal((await run({permitted: false}))[1].length, 1);
  assert.equal((await run({row: {...table, roomId: 'different'}}))[0].state, 'changed');
  assert.equal((await run({row: {...table, flag: 2}}))[0].state, 'ended');
  assert.equal((await run({mark: {}}))[0].state, 'watermark');
  assert.equal((await run({address: center.replace('qhz.', 'other.')}))[1].length, 0);
  assert.equal((await run({framed: true}))[1].length, 0);
  for (const node of [1, 2, 3, 4]) {
    const origin = 'https://qxkt' + node + '.bucm.edu.cn';
    const path = '/live/synthetic/index.m3u8?fixture=1';
    for (const port of ['', ':443']) {
      const [result] = await run({stream: origin + port + path});
      assert.equal(result.state, 'ready');
      assert.deepEqual(result.sources, [{kind: 'teacher', url: origin + path}]);
    }
  }
  for (const stream of [
    live.replace('https:', 'http:'), live.replace('qxkt3', 'qxkt5'),
    live.replace('qxkt3.bucm.edu.cn', 'qxkt2.bucm.edu.cn:8880'),
    live.replace('bucm.edu.cn', 'bucm.edu.cn.example.test'),
    live.replace('qxkt3.bucm.edu.cn', 'media.example.test'),
    live.replace('https://', 'https://user:pass@'),
    live.replace('/live/', '/other/'), live.replace('.m3u8', '.flv'),
    live.replace('.m3u8', '.ts'), live.replace('.edu.cn/', '.edu.cn\\other/'),
    ...['.', '..', '%2E%2e', '%2f', '%5C', 'nested\\path']
      .map(part => live.replace('/synthetic/', '/' + part + '/')),
    live + '#invalid', live + '#',
  ]) assert.notEqual((await run({stream}))[0].state, 'ready', stream);
  console.log('Classroom live request and permission boundary passed.');
})().catch(error => { console.error(error); process.exitCode = 1; });
