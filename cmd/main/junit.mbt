///|
struct SuiteCase {
  path : String
  code : Int32
  report : Json
}

///|
fn SuiteCase::as_json(self : SuiteCase) -> Json {
  { "path": self.path, "exit_code": self.code, "report": self.report }
}

///|
fn escape_xml(out : StringBuilder, value : String) -> Unit {
  for character in value {
    match character {
      '&' => out.write_string("&amp;")
      '<' => out.write_string("&lt;")
      '>' => out.write_string("&gt;")
      '"' => out.write_string("&quot;")
      '\'' => out.write_string("&apos;")
      '\t' => out.write_string("&#9;")
      '\n' => out.write_string("&#10;")
      '\r' => out.write_string("&#13;")
      _ => {
        let scalar = character.to_int()
        // XML 1.0 excludes terminal control bytes even in character references.
        if scalar >= 0x20 &&
          scalar != 0xfffe &&
          scalar != 0xffff &&
          !(scalar >= 0xd800 && scalar <= 0xdfff) {
          out.write_char(character)
        } else {
          out.write_char('\u{FFFD}')
        }
      }
    }
  }
}

///|
fn junit_xml(
  cases : ArrayView[SuiteCase],
  failures : Int32,
  errors : Int32,
) -> String {
  let out = StringBuilder()
  out.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
  out.write_string(
    "<testsuite name=\"MoonInteract\" tests=\"\{cases.length()}\" failures=\"\{failures}\" errors=\"\{errors}\">\n",
  )
  for result in cases {
    out.write_string("  <testcase classname=\"MoonInteract\" name=\"")
    escape_xml(out, result.path)
    out.write_string("\">")
    if result.code != 0 {
      let tag = if result.code == 1 { "failure" } else { "error" }
      let (kind, detail) = match result.report {
        { "kind": String(kind), "detail": String(detail), .. } => (kind, detail)
        _ => ("error", "Scenario failed")
      }
      out.write_string("<\{tag} type=\"")
      escape_xml(out, kind)
      out.write_string("\" message=\"")
      escape_xml(out, detail)
      out.write_string("\">")
      escape_xml(out, result.report.stringify())
      out.write_string("</\{tag}>")
    }
    out.write_string("</testcase>\n")
  }
  out.write_string("</testsuite>\n")
  out.to_string()
}
