///|
async fn main {
  @async.with_timeout(3000, async fn() {
    @pty.with_pty(
      "/bin/sh",
      [
        "-c", "printf 'Name? '; IFS= read -r name; printf 'Hello, %s!\\n' \"$name\"; test \"$name\" = MoonBit",
      ],
      async fn(pty) {
        let session = @session.Session::new(pty)
        session.expect(b"Name? ")
        pty.write(b"MoonBit\n")
        session.expect(b"Hello, MoonBit!")
        assert_eq(pty.wait(), 0)
      },
    )
  })
  println("PTY smoke test passed")
}
