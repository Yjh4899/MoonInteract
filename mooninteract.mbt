///|
pub(all) suberror PromptError {
  EmptyPrompt
  BufferLimit
  UnexpectedEof
}

///|
/// Tracks exact byte matches across reads with a fixed input budget.
pub struct PromptBuffer {
  needle : Bytes
  fallback : Array[Int32]
  limit : Int32
  mut seen : Int32
  mut matched : Int32
  mut first_end : Int32?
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
  let fallback = Array::make(needle.length(), 0)
  let mut prefix = 0
  for i in 1..<needle.length() {
    while prefix > 0 && needle[prefix] != needle[i] {
      prefix = fallback[prefix - 1]
    }
    if needle[prefix] == needle[i] {
      prefix += 1
    }
    fallback[i] = prefix
  }
  { needle, fallback, limit, seen: 0, matched: 0, first_end: None, }
}

///|
/// Return the exclusive offset of the first complete match. After a match,
/// callers start a new buffer for the next prompt.
pub fn PromptBuffer::feed(
  self : PromptBuffer,
  chunk : Bytes,
) -> Int32? raise PromptError {
  if self.first_end is Some(_) {
    return self.first_end
  }
  for byte in chunk {
    if self.seen == self.limit {
      raise BufferLimit
    }
    self.seen += 1
    while self.matched > 0 && self.needle[self.matched] != byte {
      self.matched = self.fallback[self.matched - 1]
    }
    if self.needle[self.matched] == byte {
      self.matched += 1
    }
    if self.matched == self.needle.length() {
      self.first_end = Some(self.seen)
      return self.first_end
    }
  }
  None
}
