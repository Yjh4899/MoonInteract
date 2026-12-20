///|
suberror ConfigError {
  Invalid(String)
}

///|
struct Choice {
  pattern : @prompt.Pattern
  description : String
  reply : Bytes?
  captures : Map[String, Int32]
}

///|
enum Step {
  Wait(Array[Choice])
  Send(Bytes)
  SendCapture(String)
  SendEnvironment(String)
  Exit(Int32, Int32)
}

///|
struct Scenario {
  program : String
  args : Array[StringView]
  cwd : String?
  extra_env : Map[String, String]
  inherit_env : Bool
  strip_sgr : Bool
  steps : Array[Step]
  step_timeout_ms : Int32
  timeout_ms : Int32
}

///|
fn parse_choice(value : Json) -> Choice raise {
  let (pattern, description) = match value {
    { "text": String(text), "regex"? : None, .. } if text != "" =>
      (@prompt.Exact(@utf8.encode(text)), text)
    { "regex": String(source), "text"? : None, .. } if source != "" =>
      (@prompt.Pattern::regex(source), source)
    _ =>
      raise Invalid("Each choice requires exactly one nonempty text or regex")
  }
  let reply = match value {
    { "reply": String(reply), .. } => Some(parse_line(reply))
    { "reply"? : None, .. } => None
    _ => raise Invalid("reply must be a string")
  }
  let captures = match value {
    { "capture"? : declaration, .. } => parse_captures(pattern, declaration)
    _ => abort("unreachable choice shape")
  }
  { pattern, description, reply, captures, }
}

///|
fn parse_line(line : String) -> Bytes raise {
  if line.contains("\n") || line.contains("\r") {
    raise Invalid("input and reply must each contain a single line")
  }
  @utf8.encode(line)
}

///|
fn parse_step(value : Json) -> Step raise {
  match value {
    { "op": String("expect"), .. } => Wait([parse_choice(value)])
    { "op": String("expect_any"), "choices": Array(choices), .. } if choices.length() >
      0 &&
      choices.length() <= 32 =>
      Wait(choices.map(choice => parse_choice(choice)))
    {
      "op": String("send"),
      "text": String(text),
      "from"? : None,
      "from_env"? : None,
      ..
    } => Send(parse_line(text))
    {
      "op": String("send"),
      "from": String(name),
      "text"? : None,
      "from_env"? : None,
      ..
    } => SendCapture(check_capture_name(name))
    {
      "op": String("send"),
      "from_env": String(name),
      "text"? : None,
      "from"? : None,
      ..
    } => SendEnvironment(check_input_env_name(name))
    { "op": String("send"), .. } =>
      raise Invalid("send requires exactly one text, from, or from_env string")
    {
      "op": String("exit"),
      "code": Number(code, ..),
      "output_limit"? : limit,
      ..
    } if code >= 0.0 && code <= 255.0 && code.to_int().to_double() == code =>
      Exit(code.to_int(), read_exit_limit(limit))
    _ => raise Invalid("Invalid step. Use expect, expect_any, send, or exit")
  }
}

///|
fn read_timeout(value : Json?, fallback : Int32) -> Int32 raise {
  match value {
    None => fallback
    Some(Number(n, ..)) if n >= 1.0 &&
      n <= 600000.0 &&
      n.to_int().to_double() == n => n.to_int()
    _ => raise Invalid("Timeouts must be integers between 1 and 600000 ms")
  }
}

///|
fn parse_scenario(source : String, scenario_path : String) -> Scenario raise {
  let data = @json.parse(source, reject_duplicate_keys=true)
  guard data
    is {
      "program": String(program),
      "args": Array(raw_args),
      "steps": Array(raw_steps),
      "cwd"? : cwd,
      "env"? : extra_env,
      "inherit_env"? : inherit_env,
      "strip_sgr"? : strip_sgr,
      "step_timeout_ms"? : step_timeout,
      "timeout_ms"? : timeout,
      ..
    } &&
    program != "" else {
    raise Invalid("Provide a nonempty program plus args and steps arrays")
  }
  if program.contains("\u{0}") {
    raise Invalid("program must not contain NUL")
  }
  let args = raw_args.map(arg => {
    match arg {
      String(value) if !value.contains("\u{0}") => value[:]
      _ => raise Invalid("Every program argument must be a string without NUL")
    }
  })
  if raw_steps.length() == 0 || raw_steps.length() > 256 {
    raise Invalid("Provide between 1 and 256 steps")
  }
  let steps = []
  for i, step in raw_steps {
    let parsed = parse_step(step) catch {
      Invalid(detail) => raise Invalid("Step \{i + 1}: \{detail}")
      error => raise Invalid("Step \{i + 1}: \{error}")
    }
    steps.push(parsed)
  }
  for i, step in steps {
    if (step is Exit(_, _)) != (i == steps.length() - 1) {
      raise Invalid("The scenario must have exactly one exit step, at the end")
    }
  }
  validate_capture_flow(steps[:])
  let extra_env = read_environment(extra_env)
  check_input_env_conflicts(steps[:], extra_env)
  {
    program,
    args,
    cwd: read_cwd(cwd, scenario_path),
    extra_env,
    inherit_env: read_boolean(inherit_env, "inherit_env", true),
    strip_sgr: read_boolean(strip_sgr, "strip_sgr", false),
    steps,
    step_timeout_ms: read_timeout(step_timeout, 1000),
    timeout_ms: read_timeout(timeout, 10000),
  }
}

///|
fn read_exit_limit(value : Json?) -> Int32 raise {
  match value {
    None => 1048576
    Some(Number(n, ..)) if n >= 0.0 &&
      n <= 16777216.0 &&
      n.to_int().to_double() == n => n.to_int()
    _ =>
      raise Invalid(
        "exit output_limit must be an integer between 0 and 16777216 bytes",
      )
  }
}

///|
fn read_cwd(value : Json?, scenario_path : String) -> String? raise {
  match value {
    None => None
    Some(String(raw)) if raw != "" && !raw.contains("\u{0}") => {
      let cwd = @path.Path(raw)
      if cwd.is_absolute() {
        Some(raw)
      } else {
        Some(@path.Path(scenario_path).dirname().join(cwd).to_string())
      }
    }
    _ => raise Invalid("cwd must be a nonempty path without NUL")
  }
}

///|
fn read_environment(value : Json?) -> Map[String, String] raise {
  let result : Map[String, String] = Map([])
  match value {
    None => ()
    Some(Object(entries)) =>
      for name, binding in entries {
        if name == "" || name.contains("=") || name.contains("\u{0}") {
          raise Invalid(
            "Environment variable names must be nonempty and contain neither = nor NUL",
          )
        }
        match binding {
          String(text) if !text.contains("\u{0}") => result[name] = text
          _ =>
            raise Invalid(
              "Environment variable values must be strings without NUL",
            )
        }
      }
    _ => raise Invalid("env must be an object of environment variables")
  }
  result
}

///|
fn read_boolean(value : Json?, field : String, default : Bool) -> Bool raise {
  match value {
    None => default
    Some(True) => true
    Some(False) => false
    _ => raise Invalid("\{field} must be a boolean")
  }
}
