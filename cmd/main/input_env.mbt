///|
struct PreparedInputs {
  lines : Map[String, Bytes]
  child_env : Map[String, String]
  inherit_env : Bool
}

///|
fn check_input_env_name(name : String) -> String raise ConfigError {
  let bytes = @utf8.encode(name)
  if bytes.length() == 0 ||
    bytes.length() > 128 ||
    (bytes[0] >= b'0' && bytes[0] <= b'9') {
    raise Invalid("from_env requires an environment variable identifier")
  }
  for byte in bytes {
    if !((byte >= b'a' && byte <= b'z') ||
      (byte >= b'A' && byte <= b'Z') ||
      (byte >= b'0' && byte <= b'9') ||
      byte == b'_') {
      raise Invalid("from_env requires an environment variable identifier")
    }
  }
  name
}

///|
fn check_input_env_conflicts(
  steps : ArrayView[Step],
  env : Map[String, String],
) -> Unit raise ConfigError {
  for i, step in steps {
    if step is SendEnvironment(name) && env.contains(name) {
      raise Invalid(
        "Step \{i + 1}: \{name} cannot appear in both from_env and the child env object",
      )
    }
  }
}

///|
fn prepare_inputs(scenario : Scenario) -> PreparedInputs raise ConfigError {
  let lines : Map[String, Bytes] = Map([])
  for i, step in scenario.steps {
    if step is SendEnvironment(name) && !lines.contains(name) {
      guard @env.get_env_var(name) is Some(text) else {
        raise Invalid("Step \{i + 1}: environment variable \{name} is unset")
      }
      let bytes = @utf8.encode(text)
      if bytes.length() > 4095 ||
        bytes.iter().any(byte => byte < b' ' || byte == b'\x7f') {
        raise Invalid(
          "Step \{i + 1}: \{name} must be a line of at most 4095 bytes without ASCII control characters",
        )
      }
      lines[name] = bytes
    }
  }
  if lines.length() == 0 {
    return {
      lines,
      child_env: scenario.extra_env,
      inherit_env: scenario.inherit_env,
    }
  }
  // Pass our own environment snapshot so the child's environment cannot also
  // contain the values intended only for terminal input.
  let child_env : Map[String, String] = Map([])
  if scenario.inherit_env {
    for name, value in @env.get_env_vars() {
      if !lines.contains(name) {
        child_env[name] = value
      }
    }
  }
  for name, value in scenario.extra_env {
    child_env[name] = value
  }
  { lines, child_env, inherit_env: false, }
}
