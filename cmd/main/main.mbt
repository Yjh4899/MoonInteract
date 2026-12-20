///|
suberror ScenarioFailed {
  StepFailed(Int32, Array[String], Error)
  ScenarioTimedOut(Int32)
}

///|
async fn run_scenario(scenario : Scenario) -> Unit {
  @async.with_timeout(
    scenario.timeout_ms,
    async fn() {
      @pty.with_pty(scenario.program, scenario.args[:], async fn(pty) {
        let session = @session.Session::new(pty)
        for i, step in scenario.steps {
          let expected = match step {
            Wait(choices) => choices.map(choice => choice.description)
            _ => []
          }
          try {
            match step {
              Wait(choices) => {
                let patterns = choices.map(choice => choice.pattern)
                let found = session.expect_any(
                  patterns[:],
                  timeout_ms=scenario.step_timeout_ms,
                )
                if choices[found.index].reply is Some(reply) {
                  session.send_line(reply)
                }
              }
              Send(line) => session.send_line(line)
              Exit(code, limit) =>
                session.finish(expected=code, output_limit=limit)
            }
          } catch {
            error => raise StepFailed(i + 1, expected, error)
          }
        }
      })
    },
    error=ScenarioTimedOut(scenario.timeout_ms),
  )
}

///|
fn failure(error : Error, include_tail : Bool) -> Json {
  let (step, expected, reason) = match error {
    StepFailed(index, expected, reason) => (Some(index), expected, reason)
    _ => (None, [], error)
  }
  let (kind, detail, output) = match reason {
    @session.SelectionTimedOut(ms, tail) =>
      ("timeout", "Prompt wait exceeded \{ms} ms", Some(tail))
    @session.SelectionEof(tail) =>
      ("eof", "Child exited before a prompt matched", Some(tail))
    @session.SelectionLimit(limit, tail) =>
      ("limit", "Prompt scan exceeded \{limit} bytes", Some(tail))
    @session.ExitMismatch(expected~, actual~, tail~) =>
      ("exit", "Expected \{expected}, got \{actual}", Some(tail))
    @session.ExitOutputLimit(limit, tail) =>
      ("exit_output_limit", "Exit output exceeded \{limit} bytes", Some(tail))
    ScenarioTimedOut(ms) =>
      ("scenario_timeout", "Scenario exceeded \{ms} ms", None)
    Invalid(message) => ("configuration", message, None)
    _ => ("error", "\{reason}", None)
  }
  let text = if include_tail {
    output.map(value => @utf8.decode_lossy(value[:]))
  } else {
    None
  }
  {
    "ok": false,
    "step": match step {
      Some(n) => Json::number(n.to_double())
      None => Json::null()
    },
    "kind": kind,
    "expected": Json::array(expected.map(value => Json::string(value))),
    "detail": detail,
    "output_tail": match text {
      Some(value) => Json::string(value)
      None => Json::null()
    },
  }
}

///|
async fn evaluate_file(
  path : String,
  run~ : Bool,
  include_tail~ : Bool,
) -> (Int32, Json) {
  let scenario = parse_scenario(@fs.read_file(path).text()) catch {
    Invalid(_) as error => return (2, failure(error, false))
    error => return (2, failure(Invalid("\{error}"), false))
  }
  if run {
    run_scenario(scenario) catch {
      error => return (1, failure(error, include_tail))
    }
  }
  (0, { "ok": true, "steps": scenario.steps.length() })
}

///|
async fn execute_file(path : String, run~ : Bool, include_tail~ : Bool) -> Unit {
  let (code, report) = evaluate_file(path, run~, include_tail~)
  println(report.stringify())
  if code != 0 {
    @env.exit(code)
  }
}

///|
async fn execute_suite(paths : ArrayView[String], include_tail~ : Bool) -> Unit {
  if paths.length() == 0 || paths.length() > 64 {
    usage_error()
  }
  let cases : Array[Json] = []
  let mut passed = 0
  let mut failed = 0
  let mut invalid = 0
  for path in paths {
    let (code, report) = evaluate_file(path, run=true, include_tail~)
    match code {
      0 => passed += 1
      1 => failed += 1
      _ => invalid += 1
    }
    cases.push({ "path": path, "exit_code": code, "report": report })
  }
  let report : Json = {
    "ok": failed == 0 && invalid == 0,
    "passed": passed,
    "failed": failed,
    "invalid": invalid,
    "cases": Json::array(cases),
  }
  println(report.stringify())
  if invalid > 0 {
    @env.exit(2)
  }
  if failed > 0 {
    @env.exit(1)
  }
}

///|
let usage : String =
  #|Usage: mooninteract check SCENARIO.json
  #|       mooninteract run SCENARIO.json [--no-output-tail]
  #|       mooninteract suite [--no-output-tail] SCENARIO.json [SCENARIO.json ...]

///|
fn usage_error() -> Unit {
  let report : Json = { "ok": false, "kind": "usage", "detail": usage }
  println(report.stringify())
  @env.exit(2)
}

///|
async fn main {
  match @env.args()[:] {
    [_, "check", path] => execute_file(path, run=false, include_tail=false)
    [_, "run", path] => execute_file(path, run=true, include_tail=true)
    [_, "run", path, "--no-output-tail"] =>
      execute_file(path, run=true, include_tail=false)
    [_, "suite", "--no-output-tail", .. paths] =>
      execute_suite(paths, include_tail=false)
    [_, "suite", .. paths] => execute_suite(paths, include_tail=true)
    [_, "--help"] => println(usage)
    _ => usage_error()
  }
}
