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
