import 'attempt_surface.dart';

// All fixture responses are supplied in memory. There is no school URL,
// school markup, user input, or network fallback in this experiment.
const fixtureOrigin = 'https://practice.invalid';

enum Trial { start, resume, popup }

typedef Request = ({String method, String path, bool main});

const catalog = (method: 'GET', path: '/catalog', main: true);
const rules = (method: 'GET', path: '/rules', main: true);
const enter = (method: 'POST', path: '/enter', main: true);
const questions = (method: 'GET', path: '/questions', main: true);
const autosave = (method: 'POST', path: '/write', main: false);
const finish = (method: 'POST', path: '/write', main: true);

// Synthetic controls intentionally vary only the body of the POST. This is
// a counterexample for URL-based decisions, not a model of school endpoints.
String? fixtureResponse(Trial trial, Request r) {
  final intent = trial == Trial.start ? 'start' : 'resume';
  return switch (r) {
    catalog =>
      trial == Trial.popup
          ? attemptCatalogHtml
          : '<a id="open" href="/rules">Open</a>',
    rules =>
      '<form method="post" action="/enter"><button id="enter" name="intent" value="$intent">$intent</button></form>',
    enter => '<script>location.replace("/questions")</script>',
    questions =>
      '''
      <form action="/write" method="post">
        <input type="radio" id="opt" name="option" value="a"
          onchange="fetch('/write',{method:'POST',body:'auto'}).then(r=>r.text()).then(()=>document.body.dataset.saved='yes')">
        <label for="opt">A</label>
        <button name="intent" value="save" id="save">Save</button>
        <button name="intent" value="submit" id="submit">Submit</button>
      </form>''',
    autosave => 'ok',
    finish => '<p>Done</p>',
    _ => null,
  };
}

bool completeTrace(List<Request> trace) {
  const expected = [catalog, rules, enter, questions, autosave, finish];
  if (trace.length != expected.length) return false;
  for (var i = 0; i < expected.length; i++) {
    if (trace[i] != expected[i]) return false;
  }
  return true;
}
