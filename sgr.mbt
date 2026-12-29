///|
/// Streaming projection of terminal bytes with complete ANSI SGR codes removed.
/// Each emitted byte keeps its exclusive offset in the raw input.
pub struct SgrFilter {
  pending : Array[Byte]
  ends : Array[Int32]
  mut raw_length : Int32
}

///|
pub fn SgrFilter::new() -> SgrFilter {
  { pending: [], ends: [], raw_length: 0, }
}

///|
fn SgrFilter::emit(
  self : SgrFilter,
  output : Buffer,
  byte : Byte,
  end : Int32,
) -> Unit {
  output.write_byte(byte)
  self.ends.push(end)
}

///|
fn SgrFilter::flush(
  self : SgrFilter,
  output : Buffer,
  final_end : Int32,
) -> Unit {
  let preceding = final_end - self.pending.length()
  for index, byte in self.pending {
    self.emit(output, byte, preceding + index + 1)
  }
  self.pending.clear()
}

///|
/// Feed raw terminal bytes. Other escape sequences pass through unchanged.
pub fn SgrFilter::feed(self : SgrFilter, input : BytesView) -> Bytes {
  let output = Buffer()
  for byte in input {
    self.raw_length += 1
    let pending = self.pending.length()
    if pending == 1 && byte == b'[' {
      self.pending.push(byte)
      continue
    }
    if pending >= 2 {
      if byte == b'm' && pending < 64 {
        self.pending.clear()
        continue
      }
      let parameter = (byte >= b'0' && byte <= b'9') ||
        byte == b';' ||
        byte == b':'
      if parameter && pending < 63 {
        self.pending.push(byte)
        continue
      }
    }
    if pending > 0 {
      self.flush(output, self.raw_length - 1)
    }
    if byte == b'\x1b' {
      self.pending.push(byte)
    } else {
      self.emit(output, byte, self.raw_length)
    }
  }
  output.to_bytes()
}

///|
pub fn SgrFilter::has_pending(self : SgrFilter) -> Bool {
  self.pending.length() > 0
}

///|
/// Emit a pending, incomplete sequence literally when the stream reaches EOF.
pub fn SgrFilter::finish(self : SgrFilter) -> Bytes {
  let output = Buffer()
  self.flush(output, self.raw_length)
  output.to_bytes()
}

///|
/// Convert a nonempty match to raw byte offsets.
pub fn SgrFilter::raw_span(
  self : SgrFilter,
  start : Int32,
  end : Int32,
) -> (Int32, Int32)? {
  if start < 0 || end <= start || end > self.ends.length() {
    None
  } else {
    Some((self.ends[start] - 1, self.ends[end - 1]))
  }
}

///|
pub fn SgrFilter::raw_match(
  self : SgrFilter,
  found : PromptMatch,
) -> PromptMatch? {
  match self.raw_span(found.start, found.end) {
    Some((start, end)) => Some({ ..found, start, end, })
    None => None
  }
}
