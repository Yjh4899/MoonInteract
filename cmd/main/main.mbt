///|
async fn wait_for_prompt(pty : @pty.Pty, prompt : Bytes) -> Unit {
  let buffer = @mooninteract.PromptBuffer::new(prompt, limit=4096)
  while pty.read_some(max_len=256) is Some(chunk) {
    if buffer.feed(chunk) is Some(_) {
      return
    }
  }
  raise @mooninteract.UnexpectedEof
}

///|
async fn main {
  @async.with_timeout(3000, async fn() {
    @pty.with_pty(
      "/bin/sh",
      [
        "-c", "printf 'Name? '; IFS= read -r name; printf 'Hello, %s!\\n' \"$name\"; test \"$name\" = MoonBit",
      ],
      async fn(pty) {
        wait_for_prompt(pty, b"Name? ")
        pty.write(b"MoonBit\n")
        wait_for_prompt(pty, b"Hello, MoonBit!")
        assert_eq(pty.wait(), 0)
      },
    )
  })
  println("PTY smoke test passed")
}
