///|
pub(all) suberror FinishError {
  InvalidExitOutputLimit(Int32)
  ExitOutputLimit(Int32, Bytes)
  ExitMismatch(expected~ : Int32, actual~ : Int32, tail~ : Bytes)
}

///|
fn retain_exit_tail(previous : Bytes, chunk : BytesView) -> Bytes {
  if chunk.length() >= 512 {
    return chunk[chunk.length() - 512:].to_owned()
  }
  let start = if previous.length() + chunk.length() > 512 {
    previous.length() + chunk.length() - 512
  } else {
    0
  }
  previous[start:].to_owned() + chunk.to_owned()
}

///|
/// Drain the terminal before waiting for exit, without retaining bulk output.
/// The caller supplies an overall deadline for children that never close it.
pub async fn Session::finish(
  self : Session,
  expected~ : Int32 = 0,
  output_limit~ : Int32 = 1048576,
) -> Unit {
  if output_limit < 0 || output_limit > 16777216 {
    raise InvalidExitOutputLimit(output_limit)
  }
  let mut remaining = output_limit
  let mut tail = b""
  while true {
    let max_read = if remaining < 4096 { remaining + 1 } else { 4096 }
    let chunk = if self.unread.length() > 0 {
      self.unread
    } else {
      match self.terminal.read_some(max_len=max_read) {
        Some(chunk) => chunk
        None => break
      }
    }
    let take = if chunk.length() < remaining {
      chunk.length()
    } else {
      remaining
    }
    self.unread = chunk[take:].to_owned()
    tail = retain_exit_tail(tail, chunk[:take])
    if chunk.length() > take {
      raise ExitOutputLimit(output_limit, tail)
    }
    remaining -= take
  }
  let actual = self.terminal.wait()
  if actual != expected {
    raise ExitMismatch(expected~, actual~, tail~)
  }
}
