// Executed as an async function in the official course center. Only its
// existing authenticated client may make these four read-only requests.
const command = __CLASSROOM_LIVE_COMMAND__;
const page = location.href;
const trusted = () => window === window.top &&
  location.origin === 'https://qhz.bucm.edu.cn' &&
  location.pathname === '/coursePlatform/' &&
  location.hash.split('?')[0] === '#/courseCenter/index' && location.href === page;
const status = state => JSON.stringify({state});
if (!trusted()) return status('untrusted');
if (!['list', 'prepare'].includes(command.action) ||
    !/^20\d{2}-\d{2}-\d{2}$/.test(command.date)) return status('unsupported');

let requireModule;
const moduleId = 'campus_live_' + Date.now() + '_' + Math.random().toString(36).slice(2);
try {
  if (!Array.isArray(window.webpackJsonp)) return status('initializing');
  window.webpackJsonp.push([[moduleId], {[moduleId]: (m, e, r) => { requireModule = r; }}, [[moduleId]]]);
} catch (_) {
  return status('unsupported');
} finally {
  if (requireModule?.m) delete requireModule.m[moduleId];
  if (requireModule?.c) delete requireModule.c[moduleId];
}
if (!requireModule?.m?.b775) return status('unsupported');
const client = requireModule('b775').a;
if (typeof client !== 'function') return status('unsupported');

function text(value, required = true) {
  if (value == null && !required) return '';
  if (typeof value !== 'string' || value.length > 500 || (required && !value.trim())) {
    throw new Error('invalid');
  }
  return value;
}
function time(value) {
  const input = text(value);
  if (!/^(?:[01]\d|2[0-3]):[0-5]\d(?::[0-5]\d)?$/.test(input)) throw new Error('invalid');
  return input.slice(0, 5);
}
function slot(row) {
  const begin = time(row.beginTime), end = time(row.endTime);
  if (end <= begin) throw new Error('invalid');
  return {
    timetableId: text(row.id), courseCode: text(row.courseCode), schoolCourseId: text(row.courseId),
    name: text(row.courseName), teacher: text(row.teacherName, false),
    roomId: text(row.roomId), room: text(row.roomCode, false), term: text(row.xqCode),
    begin, end, flag: String(row.flag),
  };
}
// Keep partial rows out of matching. The app checks their titles against
// the local course. Never skip a row with unknown title or conflicting ID.
function timetable(rows) {
  if (!Array.isArray(rows) || rows.length > 160) throw new Error('invalid');
  const slots = [], invalidNames = [], ids = new Set();
  for (const row of rows) {
    const name = text(row.courseName);
    const id = text(row.id);
    if (ids.has(id)) throw new Error('invalid');
    ids.add(id);
    try {
      slots.push(slot(row));
    } catch (_) {
      invalidNames.push(name);
    }
  }
  return {slots, invalidNames};
}
function normalized(name) {
  return name.trim().replace(/\s+/g, ' ').replace(/（/g, '(').replace(/）/g, ')');
}
function media(value) {
  if (typeof value !== 'string' || value.length > 8192) throw new Error('invalid');
  const url = new URL(value);
  const rawPath = value.match(/^https:\/\/[^/?#\\@]+(\/[^?#]*)/)?.[1] || '';
  if (!/^https:\/\/qxkt[1-4]\.bucm\.edu\.cn$/.test(url.origin) || url.username || url.password ||
      value.includes('#') || !rawPath.startsWith('/live/') || !rawPath.endsWith('.m3u8') ||
      /%2e|%2f|%5c|\\|(?:^|\/)\.{1,2}(?:\/|$)/i.test(rawPath)) {
    throw new Error('invalid');
  }
  return url.href;
}
async function read(url, data) {
  if (!trusted()) throw new Error('invalid');
  const response = await client({url, method: 'post', data, timeout: 6000});
  if (!trusted()) throw new Error('invalid');
  return response;
}
function form(values) {
  const result = new FormData();
  for (const [name, value] of Object.entries(values)) result.append(name, value);
  return result;
}
let stage = 'permission';
try {
  const permission = await read('/cp/courseInfo/getStudentLivePermission');
  if (permission?.livePermission === false) return status('forbidden');
  if (permission?.livePermission !== true) return status(stage);
  stage = 'schedule';
  const rows = await read('/cp/teacher/calendar/getTimeTable', {date: command.date});
  const {slots, invalidNames} = timetable(rows);
  if (command.action === 'list') return JSON.stringify({state: 'slots', slots, invalidNames});

  const expected = command.slot;
  const same = slots.filter(row =>
    row.timetableId === expected?.timetableId &&
    row.roomId === expected.roomId &&
    row.courseCode === expected.courseCode);
  if (same.length !== 1 ||
      ['schoolCourseId', 'term', 'begin', 'end'].some(key => same[0][key] !== expected[key])) {
    return status('changed');
  }
  const match = same[0];
  if (invalidNames.some(name => normalized(name) === normalized(match.name))) return status(stage);
  if (match.flag === '2') return status('ended');
  if (match.flag !== '1') return status('changed');

  stage = 'media';
  const info = (await read('/cp/course/queryVideoInfo', form({
    courseId: match.courseCode, dormId: match.roomId, timetableId: match.timetableId,
    userId: '', evalStatus: '1', templateId: '',
  })))?.result;
  if (!info?.liveMap) return status(stage);
  if (info.timetableId !== match.timetableId ||
      ![match.schoolCourseId, match.courseCode].includes(info.courseId) ||
      info.dormId !== match.roomId) return status('changed');
  const sources = [];
  for (const [kind, field] of [['ppt', 'vgaMainStream'], ['teacher', 'teacherMainStream'], ['student', 'stuMainStream']]) {
    const url = info.liveMap[field];
    if (url != null && url !== '') sources.push({kind, url: media(url)});
  }
  if (sources.length === 0) return status('missing');

  // Use the current authenticated client. A server requiring that the token
  // also be supplied in a form field must fail closed here.
  stage = 'watermark';
  const mark = await read('/bd/teachingVisitConfig/getWaterMarkStatus', form({type: '1'}));
  if (!['0', '1'].includes(String(mark?.waterMark))) return status('watermark');
  const enabled = String(mark.waterMark) === '1';
  const watermark = {enabled, text: enabled ? text(mark.waterMarkContent) : ''};
  return JSON.stringify({state: 'ready', sources, watermark});
} catch (error) {
  if (!trusted()) return status('untrusted');
  const code = error?.response?.status;
  return status(code === 401 ? 'authentication' : code === 403 ? 'forbidden' : stage);
}
