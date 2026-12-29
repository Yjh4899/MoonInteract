///|
async test "incomplete SGR at EOF exactly fills the raw scan budget" {
  @async.with_timeout(5000, async fn() {
    @pty.with_pty("/bin/sh", ["-c", "printf '\\033[3'"], async fn(pty) {
      let session = @session.Session::new(pty)
      let found = session.expect_any(
        [@prompt.Exact(b"missing"), @prompt.Exact(b"\x1b[3")],
        strip_sgr=true,
        limit=3,
      )
      assert_eq(found.index, 1)
      assert_eq(found.end, 3)
      session.assert_exit()
    })
  })
}

///|
async test "a scan limit keeps the color continuation for the next wait" {
  @async.with_timeout(5000, async fn() {
    @pty.with_pty("/bin/sh", ["-c", "printf '\\033[31mOK'"], async fn(pty) {
      let session = @session.Session::new(pty)
      let result = Ok(
        session.expect_any([@prompt.Exact(b"\x1b[3")], strip_sgr=true, limit=3),
      ) catch {
        e => Err(e)
      }
      assert_true(result is Err(@session.SelectionLimit(3, _)))
      session.expect(b"1mOK")
      session.assert_exit()
    })
  })
}

///|
async test "independent PTYs isolate simultaneous replies" {
  @async.with_timeout(5000, async fn() {
    @async.with_task_group() <| group => {
      for reply in [b"alpha", b"beta", b"gamma", b"delta"] {
        group.spawn_bg(() => {
          @pty.with_pty(
            "/bin/sh",
            [
              "-c", "printf 'Input? '; IFS= read -r value; printf 'Result:%s' \"$value\"",
            ],
            async fn(pty) {
              let session = @session.Session::new(pty)
              session.expect(b"Input? ")
              session.send_line(reply)
              session.expect(b"Result:" + reply)
              session.assert_exit()
            },
          )
        })
      }
    }
  })
}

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

///|
async test "exact wait preserves unread output at a failed scan boundary" {
  @async.with_timeout(5000, async fn() {
    @pty.with_pty("/bin/sh", ["-c", "printf '1234next'"], async fn(pty) {
      let session = @session.Session::new(pty)
      let failure = Ok(session.expect(b"??", limit=4)) catch { e => Err(e) }
      assert_true(failure is Err(@prompt.BufferLimit))
      session.expect(b"next")
      session.assert_exit()
    })
  })
}

///|
async test "regex consumption keeps a following exact prompt" {
  @async.with_timeout(5000, async fn() {
    @pty.with_pty("/bin/sh", ["-c", "printf 'Slot 42>confirm?'"], async fn(
      pty,
    ) {
      let session = @session.Session::new(pty)
      let pattern = @prompt.Pattern::regex("Slot ([0-9]+)>")
      let found = session.expect_any([pattern])
      assert_eq(found.groups[0], Some(b"42"))
      session.expect(b"confirm?")
      session.assert_exit()
    })
  })
}

///|
async test "finish accepts output exactly equal to its budget" {
  @async.with_timeout(5000, async fn() {
    @pty.with_pty("/bin/sh", ["-c", "printf 'ready1234'; exit 3"], async fn(
      pty,
    ) {
      let session = @session.Session::new(pty)
      session.expect(b"ready")
      session.finish(expected=3, output_limit=4)
    })
  })
}

///|
async test "finish reports diagnostic tail and preserves excess output" {
  @async.with_timeout(5000, async fn() {
    @pty.with_pty("/bin/sh", ["-c", "printf 'abcdef'"], async fn(pty) {
      let session = @session.Session::new(pty)
      let result = Ok(session.finish(output_limit=3)) catch { e => Err(e) }
      guard result is Err(@session.ExitOutputLimit(3, tail)) else {
        fail("expected an exit output limit error")
      }
      assert_eq(tail, b"abc")
      session.expect(b"def")
      session.finish(output_limit=0)
    })
  })
}
