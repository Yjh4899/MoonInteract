///|
test "SGR projection and raw offsets survive every split point" {
  let raw = b"\x1b[32mRe\x1b[0mady!\x1b[4mNext\x1b[0m"
  for split in 0..<=raw.length() {
    let filter = @mooninteract.SgrFilter::new()
    let first = filter.feed(raw[:split])
    let second = filter.feed(raw[split:])
    assert_eq(first + second + filter.finish(), b"Ready!Next")
    assert_eq(filter.raw_span(0, 6), Some((5, 15)))
    assert_eq(filter.raw_span(6, 10), Some((19, 23)))
  }
}

///|
test "SGR filter preserves controls other than complete style changes" {
  let filter = @mooninteract.SgrFilter::new()
  assert_eq(
    filter.feed(b"\x1b[2J\x1b]title\x07\x1b[3"),
    b"\x1b[2J\x1b]title\x07",
  )
  assert_eq(filter.finish(), b"\x1b[3")
  assert_eq(filter.raw_span(0, 14), Some((0, 14)))
}

///|
test "an oversized style-like sequence passes through literally" {
  let filter = @mooninteract.SgrFilter::new()
  let raw = b"\x1b[" + Bytes::make(100, b'7') + b"m"
  assert_eq(filter.feed(raw[:]), raw)
}
