///|
pub(all) suberror PromptError {
  EmptyPrompt
  BufferLimit
  UnexpectedEof
}

///|
/// Accumulates terminal bytes for one fixed prompt with a bounded buffer.
pub struct PromptBuffer {
  needle : Bytes
  limit : Int32
  bytes : Array[Byte]
  mut checked : Int32
}

///|
pub fn PromptBuffer::new(
  needle : Bytes,
  limit~ : Int32,
) -> PromptBuffer raise PromptError {
  if needle.length() == 0 {
    raise EmptyPrompt
  }
  if limit < needle.length() {
    raise BufferLimit
  }
  { needle, limit, bytes: [], checked: 0, }
}

///|
/// Return the end offset of the first match in the accumulated output.
pub fn PromptBuffer::feed(
  self : PromptBuffer,
  chunk : Bytes,
) -> Int32? raise PromptError {
  if chunk.length() > self.limit - self.bytes.length() {
    raise BufferLimit
  }
  for byte in chunk {
    self.bytes.push(byte)
  }
  while self.checked <= self.bytes.length() - self.needle.length() {
    let start = self.checked
    self.checked += 1
    let mut matched = true
    for i in 0..<self.needle.length() {
      if self.bytes[start + i] != self.needle[i] {
        matched = false
        break
      }
    }
    if matched {
      return Some(start + self.needle.length())
    }
  }
  None
}
