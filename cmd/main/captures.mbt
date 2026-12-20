///|
fn check_capture_name(name : String) -> String raise ConfigError {
  if name.length() == 0 || name.length() > 64 {
    raise Invalid(
      "Capture names must contain 1 to 64 ASCII letters, digits, or underscores",
    )
  }
  for character in name {
    if !((character >= 'a' && character <= 'z') ||
      (character >= 'A' && character <= 'Z') ||
      (character >= '0' && character <= '9') ||
      character == '_') {
      raise Invalid(
        "Capture names may only use ASCII letters, digits, and underscores",
      )
    }
  }
  name
}

///|
fn parse_captures(
  pattern : @prompt.Pattern,
  value : Json?,
) -> Map[String, Int32] raise ConfigError {
  let captures : Map[String, Int32] = Map([])
  if value is Some(declaration) {
    guard pattern is Regex(_) else {
      raise Invalid("capture requires a regex pattern")
    }
    guard declaration is Object(entries) && entries.length() <= 16 else {
      raise Invalid("capture must be an object with at most 16 names")
    }
    for name, group in entries {
      let name = check_capture_name(name)
      match group {
        Number(index, ..) if index >= 1.0 &&
          index <= 16.0 &&
          index.to_int().to_double() == index => captures[name] = index.to_int()
        _ =>
          raise Invalid("Capture group indices must be integers from 1 to 16")
      }
    }
  }
  captures
}

///|
/// An expect_any step can add a new guaranteed name only when every
/// alternative assigns it. Earlier assignments remain available.
fn validate_capture_flow(steps : ArrayView[Step]) -> Unit raise ConfigError {
  let assigned : Map[String, Bool] = Map([])
  for i, step in steps {
    match step {
      Wait(wait) =>
        for name, _ in wait.choices[0].captures {
          if wait.choices.all(choice => choice.captures.contains(name)) {
            assigned[name] = true
          }
        }
      SendCapture(name) if !assigned.contains(name) =>
        raise Invalid(
          "Step \{i + 1}: capture \{name} must be assigned on every preceding path",
        )
      _ => ()
    }
  }
}
