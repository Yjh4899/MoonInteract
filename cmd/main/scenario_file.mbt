///|
let max_scenario_bytes : Int32 = 1048576

///|
/// Read up to the scenario limit plus one byte so an exactly full file still
/// has its EOF checked. The bound is enforced during the read, not via stat.
async fn read_scenario_file(path : String) -> String {
  let file = @fs.open(path, mode=ReadOnly)
  defer file.close()
  let buffer = Buffer()
  while true {
    let remaining = max_scenario_bytes - buffer.length()
    let request = if remaining < 8192 { remaining + 1 } else { 8192 }
    match file.read_some(max_len=request) {
      None => break
      Some(chunk) => {
        if chunk.length() > remaining {
          raise Invalid("Scenario files must be at most 1048576 bytes")
        }
        buffer.write_bytesview(chunk[:])
      }
    }
  }
  let bytes = buffer.to_bytes()
  let offset = if bytes.has_prefix(b"\xef\xbb\xbf") { 3 } else { 0 }
  @utf8.decode(bytes[offset:]) catch {
    _ => raise Invalid("Scenario files must be valid UTF-8")
  }
}
