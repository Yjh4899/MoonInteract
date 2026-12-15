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
