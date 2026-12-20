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
async fn load_scenario(path : String, include_tail : Bool) -> Scenario {
  parse_scenario(@fs.read_file(path).text()) catch {
    error => {
      println(failure(error, include_tail).stringify())
      @env.exit(2)
    }
  }
}

///|
async fn execute_file(path : String, include_tail : Bool) -> Unit {
  let scenario = load_scenario(path, include_tail)
  run_scenario(scenario) catch {
    error => {
      println(failure(error, include_tail).stringify())
      @env.exit(1)
    }
  }
  let report : Json = { "ok": true, "steps": scenario.steps.length() }
  println(report.stringify())
}

///|
let usage : String = "Usage: mooninteract check SCENARIO.json | run SCENARIO.json [--no-output-tail]"

///|
async fn main {
  match @env.args()[:] {
    [_, "check", path] => {
      let scenario = load_scenario(path, false)
      let report : Json = { "ok": true, "steps": scenario.steps.length() }
      println(report.stringify())
    }
    [_, "run", path] => execute_file(path, true)
    [_, "run", path, "--no-output-tail"] => execute_file(path, false)
    [_, "--help"] => println(usage)
    _ => {
      let report : Json = { "ok": false, "kind": "usage", "detail": usage }
      println(report.stringify())
      @env.exit(2)
    }
  }
}
