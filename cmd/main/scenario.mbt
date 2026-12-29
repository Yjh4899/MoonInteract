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
struct WaitStep {
  choices : Array[Choice]
  timeout_ms : Int32
  scan_limit : Int32
}

///|
struct TerminalSize {
  rows : Int32
  cols : Int32
}

///|
enum Step {
  Wait(WaitStep)
  Send(Bytes)
  SendCapture(String)
  SendEnvironment(String)
  SendKey(@session.TerminalKey)
  Resize(TerminalSize)
  Exit(Int32, Int32)
}

///|
struct Scenario {
  program : String
  args : Array[StringView]
  cwd : String?
  terminal : TerminalSize?
  extra_env : Map[String, String]
  inherit_env : Bool
  strip_sgr : Bool
  steps : Array[Step]
  timeout_ms : Int32
}

///|
fn parse_choice(value : Json) -> Choice raise {
  let (pattern, description) = match value {
    { "text": String(text), "regex"? : None, .. } if text != "" =>
      (@prompt.Exact(@utf8.encode(text)), text)
    { "regex": String(source), "text"? : None, .. } if source != "" => {
      let pattern = @prompt.Pattern::regex(source)
      @prompt.validate_patterns([pattern]) catch {
        @prompt.ZeroWidthMatch =>
          raise Invalid(
            "Regex must consume at least one byte. Remove empty alternatives or optional-only patterns",
          )
        _ => raise Invalid("Invalid prompt pattern")
      }
      (pattern, source)
    }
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
fn parse_step(value : Json, default_timeout : Int32) -> Step raise {
  match value {
    { "op": String("expect"), .. } =>
      parse_wait(value, [parse_choice(value)], default_timeout)
    { "op": String("expect_any"), "choices": Array(choices), .. } if choices.length() >
      0 &&
      choices.length() <= 32 =>
      parse_wait(
        value,
        choices.map(choice => {
          if choice is { "timeout_ms"? : timeout, "scan_limit"? : limit, .. } &&
            (timeout is Some(_) || limit is Some(_)) {
            raise Invalid(
              "Place timeout_ms and scan_limit on the expect_any step",
            )
          }
          parse_choice(choice)
        }),
        default_timeout,
      )
    { "op": String("send"), .. } => parse_send(value)
    { "op": String("resize"), .. } => Resize(parse_terminal_size(value))
    {
      "op": String("exit"),
      "code": Number(code, ..),
      "output_limit"? : limit,
      ..
    } if code >= 0.0 && code <= 255.0 && code.to_int().to_double() == code =>
      Exit(code.to_int(), read_exit_limit(limit))
    _ =>
      raise Invalid(
        "Invalid step. Use expect, expect_any, send, resize, or exit",
      )
  }
}

///|
fn parse_wait(
  value : Json,
  choices : Array[Choice],
  default_timeout : Int32,
) -> Step raise {
  guard value is { "timeout_ms"? : timeout, "scan_limit"? : limit, .. } else {
    raise Invalid("Expected a wait step object")
  }
  Wait({
    choices,
    timeout_ms: read_positive_int(
      timeout, default_timeout, 600000, "timeout_ms",
    ),
    scan_limit: read_positive_int(limit, 4096, 65536, "scan_limit"),
  })
}

///|
fn read_positive_int(
  value : Json?,
  fallback : Int32,
  maximum : Int32,
  field : String,
) -> Int32 raise ConfigError {
  match value {
    None => fallback
    Some(Number(number, ..)) if number >= 1.0 &&
      number <= maximum.to_double() &&
      number.to_int().to_double() == number => number.to_int()
    _ => raise Invalid("\{field} must be an integer between 1 and \{maximum}")
  }
}

///|
fn check_fields(
  value : Json,
  allowed : ArrayView[String],
  location : String,
) -> Unit raise ConfigError {
  if value is Object(fields) {
    for key, _ in fields {
      if !allowed.contains(key) {
        raise Invalid("\{location}: unknown field '\{key}'")
      }
    }
  }
}

///|
fn check_step_fields(value : Json) -> Unit raise ConfigError {
  guard value is { "op": String(op), .. } else { return }
  match op {
    "expect" =>
      check_fields(
        value,
        ["op", "text", "regex", "reply", "capture", "timeout_ms", "scan_limit"],
        op,
      )
    "expect_any" => {
      check_fields(value, ["op", "choices", "timeout_ms", "scan_limit"], op)
      if value is { "choices": Array(choices), .. } {
        for i, choice in choices {
          check_fields(
            choice,
            ["text", "regex", "reply", "capture"],
            "Choice \{i + 1}",
          )
        }
      }
    }
    "send" => check_fields(value, ["op", "text", "from", "from_env", "key"], op)
    "resize" => check_fields(value, ["op", "rows", "cols"], op)
    "exit" => check_fields(value, ["op", "code", "output_limit"], op)
    _ => ()
  }
}

///|
fn parse_scenario(
  source : String,
  scenario_path : String,
  strict~ : Bool = false,
) -> Scenario raise {
  let data = @json.parse(source, reject_duplicate_keys=true)
  if data is { "$schema": schema, .. } && !(schema is String(_)) {
    raise Invalid("$schema must be a string")
  }
  guard data
    is {
      "program": String(program),
      "args": Array(raw_args),
      "steps": Array(raw_steps),
      "cwd"? : cwd,
      "terminal"? : terminal,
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
  if strict {
    check_fields(
      data,
      [
        "$schema", "program", "args", "cwd", "terminal", "env", "inherit_env", "strip_sgr",
        "timeout_ms", "step_timeout_ms", "steps",
      ],
      "Scenario",
    )
    if terminal is Some(size) {
      check_fields(size, ["rows", "cols"], "terminal")
    }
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
  let default_timeout = read_positive_int(
    step_timeout, 1000, 600000, "step_timeout_ms",
  )
  let steps = []
  for i, step in raw_steps {
    let parsed = try {
      if strict {
        check_step_fields(step)
      }
      parse_step(step, default_timeout)
    } catch {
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
    terminal: terminal.map(value => parse_terminal_size(value)),
    extra_env,
    inherit_env: read_boolean(inherit_env, "inherit_env", true),
    strip_sgr: read_boolean(strip_sgr, "strip_sgr", false),
    steps,
    timeout_ms: read_positive_int(timeout, 10000, 600000, "timeout_ms"),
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

///|
fn parse_send(value : Json) -> Step raise {
  match value {
    {
      "text"? : text,
      "from"? : capture,
      "from_env"? : input_env,
      "key"? : key,
      ..
    } =>
      match (text, capture, input_env, key) {
        (Some(String(text)), None, None, None) => Send(parse_line(text))
        (None, Some(String(name)), None, None) =>
          SendCapture(check_capture_name(name))
        (None, None, Some(String(name)), None) =>
          SendEnvironment(check_input_env_name(name))
        (None, None, None, Some(String(name))) =>
          SendKey(parse_terminal_key(name))
        _ =>
          raise Invalid(
            "send requires exactly one text, from, from_env, or key string",
          )
      }
    _ => raise Invalid("send must be an object")
  }
}

///|
fn parse_terminal_key(name : String) -> @session.TerminalKey raise ConfigError {
  match name {
    "enter" => Enter
    "tab" => Tab
    "escape" => Escape
    "backspace" => Backspace
    "ctrl_c" => CtrlC
    "ctrl_d" => CtrlD
    _ =>
      raise Invalid(
        "key must be enter, tab, escape, backspace, ctrl_c, or ctrl_d",
      )
  }
}

///|
fn parse_terminal_size(value : Json) -> TerminalSize raise ConfigError {
  guard value is { "rows": rows, "cols": cols, .. } else {
    raise Invalid("Terminal size requires rows and cols")
  }
  {
    rows: read_positive_int(Some(rows), 24, 65535, "rows"),
    cols: read_positive_int(Some(cols), 80, 65535, "cols"),
  }
}
