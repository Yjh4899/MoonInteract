///|
suberror ScenarioFailed {
  StepFailed(Int32, Array[String], Error)
  ScenarioTimedOut(Int32)
  CaptureUnavailable(String, Int32)
}

///|
async fn run_scenario(scenario : Scenario, inputs : PreparedInputs) -> Unit {
  @async.with_timeout(
    scenario.timeout_ms,
    async fn() {
      @pty.with_pty(
        scenario.program,
        scenario.args[:],
        cwd?=scenario.cwd.map(dir => dir[:]),
        rows?=scenario.terminal.map(size => size.rows),
        cols?=scenario.terminal.map(size => size.cols),
        extra_env=inputs.child_env,
        inherit_env=inputs.inherit_env,
        async fn(pty) {
          let session = @session.Session::new(pty)
          let captured : Map[String, Bytes] = Map([])
          for i, step in scenario.steps {
            let expected = match step {
              Wait(wait) => wait.choices.map(choice => choice.description)
              _ => []
            }
            try {
              match step {
                Wait(wait) => {
                  let patterns = wait.choices.map(choice => choice.pattern)
                  let found = session.expect_any(
                    patterns[:],
                    timeout_ms=wait.timeout_ms,
                    limit=wait.scan_limit,
                    strip_sgr=scenario.strip_sgr,
                  )
                  let choice = wait.choices[found.index]
                  for name, index in choice.captures {
                    match found.groups[index - 1] {
                      Some(value) => captured[name] = value
                      None => raise CaptureUnavailable(name, index)
                    }
                  }
                  if choice.reply is Some(reply) {
                    session.send_line(reply)
                  }
                }
                Send(line) => session.send_line(line)
                SendCapture(name) => session.send_line(captured[name])
                SendEnvironment(name) => session.send_line(inputs.lines[name])
                SendKey(key) => session.send_key(key)
                Resize(size) => session.resize(rows=size.rows, cols=size.cols)
                Exit(code, limit) =>
                  session.finish(expected=code, output_limit=limit)
              }
            } catch {
              error => raise StepFailed(i + 1, expected, error)
            }
          }
        },
      )
    },
    error=ScenarioTimedOut(scenario.timeout_ms),
  )
}

///|
fn failure(
  error : Error,
  include_tail : Bool,
  private_input~ : Bool = false,
) -> Json {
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
    CaptureUnavailable(name, index) =>
      ("capture", "Capture \{name} did not produce group \{index}", None)
    ScenarioTimedOut(ms) =>
      ("scenario_timeout", "Scenario exceeded \{ms} ms", None)
    Invalid(message) => ("configuration", message, None)
    _ if private_input =>
      ("error", "Scenario failed while using private terminal input", None)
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
  let scenario = parse_scenario(read_scenario_file(path), path) catch {
    Invalid(_) as error => return (2, failure(error, false))
    error => return (2, failure(Invalid("\{error}"), false))
  }
  if run {
    let inputs = prepare_inputs(scenario) catch {
      error => return (2, failure(error, false))
    }
    let private_input = inputs.lines.length() > 0
    run_scenario(scenario, inputs) catch {
      error =>
        return (
          1,
          failure(error, include_tail && !private_input, private_input~),
        )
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
async fn execute_suite(
  paths : ArrayView[String],
  include_tail~ : Bool,
  junit~ : String?,
) -> Unit {
  if paths.length() == 0 || paths.length() > 64 {
    usage_error()
  }
  let cases : Array[SuiteCase] = []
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
    cases.push({ path, code, report, })
  }
  let report_error = match junit {
    None => None
    Some(path) =>
      try {
        @fs.write_file(
          path,
          junit_xml(cases[:], failed, invalid),
          create_mode=CreateNew,
        )
        None
      } catch {
        error => Some("Could not write JUnit report: \{error}")
      }
  }
  let report : Json = {
    "ok": failed == 0 && invalid == 0 && report_error is None,
    "passed": passed,
    "failed": failed,
    "invalid": invalid,
    "cases": Json::array(cases.map(result => result.as_json())),
  }
  if report_error is Some(message) && report is Object(fields) {
    fields["report_error"] = Json::string(message)
  }
  println(report.stringify())
  if invalid > 0 || report_error is Some(_) {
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
  #|       mooninteract suite [--no-output-tail] [--junit REPORT.xml] [--] SCENARIO.json ...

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
    [_, "suite", .. args] => parse_suite_args(args)
    [_, "--help"] => println(usage)
    _ => usage_error()
  }
}

///|
async fn parse_suite_args(args : ArrayView[String]) -> Unit {
  let mut include_tail = true
  let mut junit = None
  let mut i = 0
  while i < args.length() {
    match args[i] {
      "--" => {
        i += 1
        break
      }
      "--no-output-tail" => {
        include_tail = false
        i += 1
      }
      "--junit" => {
        if junit is Some(_) ||
          i + 1 >= args.length() ||
          args[i + 1] == "" ||
          args[i + 1].has_prefix("--") {
          usage_error()
        }
        junit = Some(args[i + 1])
        i += 2
      }
      arg if arg.has_prefix("--") => usage_error()
      _ => break
    }
  }
  execute_suite(args[i:], include_tail~, junit~)
}
