///|
pub(all) enum Pattern {
  Exact(Bytes)
  Regex(@bytes.BytesRegex)
}

///|
pub fn Pattern::regex(source : StringView) -> Pattern raise {
  Regex(@bytes.BytesRegex(source))
}

///|
pub(all) suberror PatternError {
  InvalidPatterns
  ZeroWidthMatch
}

///|
pub struct PromptMatch {
  index : Int32
  start : Int32
  end : Int32
  content : Bytes
  groups : Array[Bytes?]
}

///|
pub fn validate_patterns(
  patterns : ArrayView[Pattern],
) -> Unit raise PatternError {
  if patterns.length() == 0 || patterns.length() > 32 {
    raise InvalidPatterns
  }
  for pattern in patterns {
    match pattern {
      Exact(b"") => raise InvalidPatterns
      Regex(regex) if regex.execute(b""[:]) is Some(_) => raise ZeroWidthMatch
      _ => ()
    }
  }
}

///|
/// Among complete matches, prefer the earliest start and then declaration order.
pub fn find_prompt(
  output : Bytes,
  patterns : ArrayView[Pattern],
) -> PromptMatch? raise PatternError {
  let mut best : PromptMatch? = None
  let mut zero_width = false
  for index, pattern in patterns {
    let candidate = match pattern {
      Exact(needle) =>
        output
        .find(needle[:])
        .map(start => {
          index,
          start,
          end: start + needle.length(),
          content: needle,
          groups: [],
        })
      Regex(regex) =>
        match regex.execute(output[:]) {
          None => None
          Some(found) => {
            let content = found.content().to_owned()
            if content.length() == 0 {
              zero_width = true
              continue
            }
            let start = found.before().length()
            let groups = []
            // The API exposes numbered groups individually; missing and unmatched
            // groups both return None, so reserve a fixed capture budget.
            for i in 1..<=16 {
              groups.push(found.group(i).map(value => value.to_owned()))
            }
            Some({
              index,
              start,
              end: start + content.length(),
              content,
              groups,
            })
          }
        }
    }
    if candidate is Some(next) {
      if best is None || (best is Some(current) && next.start < current.start) {
        best = candidate
      }
    }
  }
  if best is None && zero_width {
    raise ZeroWidthMatch
  }
  best
}
