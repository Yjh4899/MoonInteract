///|
async fn main {
  @async.with_timeout(5000, async fn() {
    @pty.with_pty(
      "/bin/sh",
      [
        "-c", "printf 'Name? '; IFS= read -r name; printf 'Created %s\\n' \"$name\"; test \"$name\" = demo",
      ],
      async fn(pty) {
        let session = @session.Session::new(pty)
        session.expect_within(b"Name? ", timeout_ms=2000)
        session.send_line(b"demo")
        session.expect(b"Created demo")
        session.assert_exit()
      },
    )
  })
  println("Wizard passed")
}
