///|
test "capture byte regex and resolve earliest start and declaration order" {
  let regex = @mooninteract.Pattern::regex("Room ([0-9]+):")
  let patterns = [
    @mooninteract.Exact(b"tail"),
    regex,
    @mooninteract.Exact(b"Room"),
  ]
  guard @mooninteract.find_prompt(b"prefix Room 42: tail", patterns[:])
    is Some(found) else {
    fail("expected a match")
  }
  assert_eq(found.index, 1)
  assert_eq(found.start, 7)
  assert_eq(found.end, 15)
  assert_eq(found.groups[0], Some(b"42"))
}

///|
test "preflight rejects empty matches and keeps consuming alternatives usable" {
  for source in ["^", "a*", "$"] {
    let regex = @mooninteract.Pattern::regex(source)
    let result = Ok(@mooninteract.validate_patterns([regex])) catch {
      e => Err(e)
    }
    assert_true(result is Err(@mooninteract.ZeroWidthMatch))
    let match_result = @mooninteract.find_prompt(b"ok", [
      @mooninteract.Exact(b"ok"),
      regex,
    ])
    assert_true(match_result is Some({ index: 0, .. }))
  }
}

///|
test "reject regex that would consume no output" {
  let regex = @mooninteract.Pattern::regex("^")
  let result = Ok(@mooninteract.find_prompt(b"text", [regex])) catch {
    e => Err(e)
  }
  assert_true(result is Err(@mooninteract.ZeroWidthMatch))
}

///|
test "incremental exact set matches the whole-buffer rule for every read split" {
  let bytes = b"aaababa tail"
  let needles = [
    b"b", b"aaababa", b"aaab", b"longer than the entire scan budget",
  ]
  let patterns = needles.map(needle => @mooninteract.Exact(needle))
  for split in 0..<=bytes.length() {
    let matcher = @mooninteract.ExactPromptSet::new(
      needles[:],
      limit=bytes.length(),
    )
    let initial = bytes[:split].to_owned()
    let expected_first = @mooninteract.find_prompt(initial, patterns[:])
    let expected = match expected_first {
      Some(found) => found
      None => @mooninteract.find_prompt(bytes, patterns[:]).unwrap()
    }
    let actual = match matcher.feed(initial) {
      Some(found) => found
      None => matcher.feed(bytes[split:].to_owned()).unwrap()
    }
    assert_eq(actual.index, expected.index)
    assert_eq(actual.start, expected.start)
    assert_eq(actual.end, expected.end)
  }
}

///|
test "exact alternatives stay incremental across a full scan window" {
  let needles = Array::make(32, b"never")
  needles[31] = b"END!"
  let candidate = @mooninteract.ExactPromptSet::new(needles[:], limit=65536)
  let noise = Bytes::make(256, b'x')
  for _ in 0..<255 {
    assert_true(candidate.feed(noise) is None)
  }
  assert_true(candidate.feed(b"EN") is None)
  guard candidate.feed(b"D!response") is Some(found) else {
    fail("missing final prompt")
  }
  assert_eq(found.index, 31)
  assert_eq(found.end, 65284)
}
