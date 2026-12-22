///|
pub(all) suberror TerminalSizeError {
  InvalidTerminalSize(rows~ : Int32, cols~ : Int32)
}

///|
pub fn Session::resize(
  self : Session,
  rows~ : Int32,
  cols~ : Int32,
) -> Unit raise {
  if rows < 1 || rows > 65535 || cols < 1 || cols > 65535 {
    raise InvalidTerminalSize(rows~, cols~)
  }
  self.terminal.resize(rows~, cols~)
}
