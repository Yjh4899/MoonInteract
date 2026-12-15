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
        session.expect_within(b"Name? ", timeout_ms=1000)
        session.send_line(b"MoonBit")
        session.expect_within(b"Hello, MoonBit!", timeout_ms=1000)
        assert_eq(pty.wait(), 0)
      },
    )
  })
  println("PTY smoke test passed")
}
