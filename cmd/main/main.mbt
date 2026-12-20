///|
suberror ScenarioFailed {
  StepFailed(Int32, Array[String], Error)
}

///|
async fn run_scenario(scenario : Scenario) -> Unit {
  @async.with_timeout(scenario.timeout_ms, async fn() {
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
            Exit(code) => session.assert_exit(expected=code)
          }
        } catch {
          error => raise StepFailed(i + 1, expected, error)
        }
      }
    })
  })
}

///|
fn failure(error : Error) -> Json {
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
    @session.UnexpectedExit(expected~, actual~) =>
      ("exit", "Expected \{expected}, got \{actual}", None)
    Invalid(message) => ("configuration", message, None)
    _ => ("error", "\{reason}", None)
  }
  let text = output.map(value => @utf8.decode_lossy(value[:]))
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
async fn main {
  match @env.args()[:] {
    [_, "run", path] => {
      let scenario = parse_scenario(@fs.read_file(path).text()) catch {
        error => {
          println(failure(error).stringify())
          @env.exit(2)
        }
      }
      run_scenario(scenario) catch {
        error => {
          println(failure(error).stringify())
          @env.exit(1)
        }
      }
      let report : Json = { "ok": true, "steps": scenario.steps.length() }
      println(report.stringify())
    }
    [_, "--help"] => println("Usage: mooninteract run SCENARIO.json")
    _ => {
      let report : Json = {
        "ok": false,
        "kind": "usage",
        "detail": "Usage: mooninteract run SCENARIO.json",
      }
      println(report.stringify())
      @env.exit(2)
    }
  }
}
