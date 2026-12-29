///|
pub(all) suberror SelectionError {
  SelectionTimedOut(Int32, Bytes)
  SelectionEof(Bytes)
  SelectionLimit(Int32, Bytes)
  InvalidSelectionLimit(Int32)
}

///|
fn diagnostic_tail(output : Bytes) -> Bytes {
  let start = if output.length() > 512 { output.length() - 512 } else { 0 }
  output[start:].to_owned()
}

///|
/// Wait for one of several complete patterns. Unread suffixes are preserved.
/// Matching is performed after each read and is bounded by limit.
pub async fn Session::expect_any(
  self : Session,
  patterns : ArrayView[@prompt.Pattern],
  timeout_ms~ : Int32 = 1000,
  limit~ : Int32 = 4096,
  strip_sgr~ : Bool = false,
) -> @prompt.PromptMatch {
  @prompt.validate_patterns(patterns)
  if timeout_ms <= 0 {
    raise InvalidDeadline(timeout_ms)
  }
  if limit <= 0 || limit > 65536 {
    raise InvalidSelectionLimit(limit)
  }
  let exact = exact_prompt_set(patterns, limit)
  let scanned = Buffer()
  let filter = if strip_sgr { Some(@prompt.SgrFilter::new()) } else { None }
  let visible = Buffer()
  let matched = @async.with_timeout_opt(timeout_ms, async fn() {
    while true {
      let room = limit - scanned.length()
      let chunk = if room == 0 {
        // Only EOF can make a partial SGR visible at the exact byte boundary.
        // Keep a lookahead byte for the next wait. Bound the probe for a live PTY.
        if self.unread.length() == 0 &&
          filter is Some(projector) &&
          projector.has_pending() {
          match
            @async.with_timeout_opt(25, async fn() {
              self.terminal.read_some(max_len=1)
            }) {
            Some(None) => None
            Some(Some(extra)) => {
              self.unread = extra
              raise SelectionLimit(limit, diagnostic_tail(scanned.to_bytes()))
            }
            None =>
              raise SelectionLimit(limit, diagnostic_tail(scanned.to_bytes()))
          }
        } else {
          raise SelectionLimit(limit, diagnostic_tail(scanned.to_bytes()))
        }
      } else if self.unread.length() > 0 {
        Some(self.unread)
      } else {
        self.terminal.read_some(max_len=256)
      }
      let next = match chunk {
        Some(chunk) => {
          let take = if chunk.length() < room { chunk.length() } else { room }
          self.unread = chunk[take:].to_owned()
          scanned.write_bytesview(chunk[:take])
          match filter {
            Some(projector) => projector.feed(chunk[:take])
            None => chunk[:take].to_owned()
          }
        }
        None =>
          match filter {
            Some(projector) => projector.finish()
            None => b""
          }
      }
      let candidate = match exact {
        Some(matcher) => matcher.feed(next)
        None if !strip_sgr => @prompt.find_prompt(scanned.to_bytes(), patterns)
        None => {
          visible.write_bytesview(next[:])
          @prompt.find_prompt(visible.to_bytes(), patterns)
        }
      }
      if candidate is Some(found) {
        let found = match filter {
          Some(projector) => projector.raw_match(found).unwrap()
          None => found
        }
        let data = scanned.to_bytes()
        self.unread = data[found.end:].to_owned() + self.unread
        return found
      }
      if chunk is None {
        raise SelectionEof(diagnostic_tail(scanned.to_bytes()))
      }
    }
    abort("unreachable")
  })
  match matched {
    Some(found) => found
    None =>
      raise SelectionTimedOut(timeout_ms, diagnostic_tail(scanned.to_bytes()))
  }
}

///|
fn exact_prompt_set(
  patterns : ArrayView[@prompt.Pattern],
  limit : Int32,
) -> @prompt.ExactPromptSet? raise {
  let needles = []
  for pattern in patterns {
    match pattern {
      Exact(needle) => needles.push(needle)
      Regex(_) => return None
    }
  }
  Some(@prompt.ExactPromptSet::new(needles[:], limit~))
}
