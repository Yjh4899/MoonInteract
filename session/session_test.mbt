///|
async test "two prompts in one write and two rounds of input" {
  @async.with_timeout(5000, async fn() {
    @pty.with_pty(
      "/bin/sh",
      [
        "-c", "printf 'setup:Name? '; IFS= read -r name; printf 'Template? '; IFS= read -r template; printf 'Created %s from %s\\n' \"$name\" \"$template\"; test \"$name:$template\" = demo:cli",
      ],
      async fn(pty) {
        let session = @session.Session::new(pty)
        session.expect(b"setup:")
        session.expect(b"Name? ")
        session.send_line(b"demo")
        session.expect(b"Template? ")
        session.send_line(b"cli")
        session.expect(b"Created demo from cli")
        session.assert_exit()
      },
    )
  })
}

///|
async test "consume final output before EOF and preserve child failure status" {
  @async.with_timeout(5000, async fn() {
    @pty.with_pty("/bin/sh", ["-c", "printf 'fatal'; exit 7"], async fn(pty) {
      let session = @session.Session::new(pty)
      session.expect(b"fatal")
      let later = Ok(session.expect(b"next prompt")) catch { e => Err(e) }
      assert_true(later is Err(@prompt.UnexpectedEof))
      let status = Ok(session.assert_exit()) catch { e => Err(e) }
      assert_true(status is Err(@session.UnexpectedExit(expected=0, actual=7)))
    })
  })
}

///|
async test "quiet child times out and the session can start a new exchange" {
  @async.with_timeout(5000, async fn() {
    @pty.with_pty(
      "/bin/sh",
      [
        "-c", "printf 'ready'; IFS= read -r line; printf 'complete:%s' \"$line\"",
      ],
      async fn(pty) {
        let session = @session.Session::new(pty)
        session.expect(b"ready")
        let timeout = Ok(session.expect_within(b"absent", timeout_ms=50)) catch {
          e => Err(e)
        }
        assert_true(timeout is Err(@session.DeadlineExceeded(50)))
        session.send_line(b"resume")
        session.expect(b"complete:resume")
        session.assert_exit()
      },
    )
  })
}
