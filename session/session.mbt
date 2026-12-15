///|
/// A sequential conversation on a PTY owned by its caller.
pub struct Session {
  terminal : @pty.Pty
  mut unread : Bytes
}

///|
pub fn Session::new(terminal : @pty.Pty) -> Session {
  { terminal, unread: b"", }
}

///|
/// Wait for an exact prompt and keep any bytes following the match.
pub async fn Session::expect(
  self : Session,
  needle : Bytes,
  limit~ : Int32 = 4096,
) -> Unit {
  let matcher = @prompt.PromptBuffer::new(needle, limit~)
  let mut preceding = 0
  while true {
    let chunk = if self.unread.length() > 0 {
      self.unread
    } else {
      match self.terminal.read_some(max_len=256) {
        Some(chunk) => chunk
        None => raise @prompt.UnexpectedEof
      }
    }
    self.unread = b""
    match matcher.feed(chunk) {
      Some(end) => {
        self.unread = chunk[end - preceding:].to_owned()
        return
      }
      None => preceding += chunk.length()
    }
  }
}

///|
pub(all) suberror ExpectTimeout {
  DeadlineExceeded(Int32)
  InvalidDeadline(Int32)
}

///|
/// Set one deadline for the whole wait, including successful partial reads.
pub async fn Session::expect_within(
  self : Session,
  needle : Bytes,
  timeout_ms~ : Int32,
  limit~ : Int32 = 4096,
) -> Unit {
  if timeout_ms <= 0 {
    raise InvalidDeadline(timeout_ms)
  }
  @async.with_timeout(
    timeout_ms,
    async fn() { self.expect(needle, limit~) },
    error=DeadlineExceeded(timeout_ms),
  )
}
