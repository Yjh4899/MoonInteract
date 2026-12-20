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
test "reject regex that would consume no output" {
  let regex = @mooninteract.Pattern::regex("^")
  let result = Ok(@mooninteract.find_prompt(b"text", [regex])) catch {
    e => Err(e)
  }
  assert_true(result is Err(@mooninteract.ZeroWidthMatch))
}
