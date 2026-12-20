///|
/// Terminal key bytes for common interactive input. The child terminal mode
/// determines whether each byte is consumed as input or interpreted as a key.
pub(all) enum TerminalKey {
  Enter
  Tab
  Escape
  Backspace
  CtrlC
  CtrlD
}

///|
/// Send one terminal key without appending a line ending.
pub async fn Session::send_key(self : Session, key : TerminalKey) -> Unit {
  let bytes = match key {
    Enter => b"\r"
    Tab => b"\t"
    Escape => b"\x1b"
    Backspace => b"\x7f"
    CtrlC => b"\x03"
    CtrlD => b"\x04"
  }
  self.terminal.write(bytes)
}
