///|
test "a prompt may span reads" {
  let buffer = @mooninteract.PromptBuffer::new(b"Name? ", limit=32)
  assert_eq(buffer.feed(b"Hi\r\nNa"), None)
  assert_eq(buffer.feed(b"me? "), Some(10))
}

///|
test "overlapping candidates find the first complete prompt" {
  let buffer = @mooninteract.PromptBuffer::new(b"aab", limit=8)
  assert_eq(buffer.feed(b"aaa"), None)
  assert_eq(buffer.feed(b"b"), Some(4))
}

///|
test "buffer rejects overflow" {
  let buffer = @mooninteract.PromptBuffer::new(b"?", limit=3)
  assert_eq(buffer.feed(b"abc"), None)
  assert_true(
    (Ok(buffer.feed(b"x")) catch { e => Err(e) })
    is Err(@mooninteract.BufferLimit),
  )
}

///|
test "exact byte matching is independent of every two-way split" {
  let output = b"aaabaaab\x00\xe4\xb8\xad!"
  for split in 0..<=output.length() {
    let buffer = @mooninteract.PromptBuffer::new(
      b"ab\x00\xe4\xb8\xad",
      limit=output.length(),
    )
    let first = buffer.feed(output[:split].to_owned())
    let result = match first {
      Some(_) => first
      None => buffer.feed(output[split:].to_owned())
    }
    assert_eq(result, Some(12))
  }
}

///|
test "match at the exact budget survives trailing bytes in a read" {
  let buffer = @mooninteract.PromptBuffer::new(b"?", limit=3)
  assert_eq(buffer.feed(b"ab?another prompt"), Some(3))
  assert_eq(buffer.feed(b""), Some(3))
}
