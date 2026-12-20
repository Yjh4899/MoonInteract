///|
struct Workload {
  name : String
  input_bytes : Int32
  chunk_bytes : Int32
  verify : () -> Unit raise
}

///|
fn exact_workloads() -> Array[Workload] {
  let noise = Bytes::make(256, b'x')
  let marker = b"ready:42>"
  let chunks = Array::make(127, noise)
  chunks.push(b"rea")
  chunks.push(b"dy:42>")
  let needles = Array::make(16, b"missing>")
  needles[15] = marker
  let patterns = needles.map(needle => @prompt.Exact(needle))
  let total = 127 * 256 + marker.length()
  let check = fn(found : @prompt.PromptMatch?) raise {
    guard found is Some(hit) else { fail("benchmark input did not match") }
    assert_eq(hit.index, 15)
    assert_eq(hit.start, total - marker.length())
    assert_eq(hit.end, total)
  }
  [
    {
      name: "exact_incremental",
      input_bytes: total,
      chunk_bytes: 256,
      verify: fn() raise {
        let matcher = @prompt.ExactPromptSet::new(needles[:], limit=total)
        let mut found = None
        for chunk in chunks {
          found = matcher.feed(chunk)
        }
        check(found)
      },
    },
    {
      name: "exact_rescan_reference",
      input_bytes: total,
      chunk_bytes: 256,
      verify: fn() raise {
        let buffer = Buffer(capacity=total)
        let mut found = None
        for chunk in chunks {
          buffer.write_bytesview(chunk[:])
          found = @prompt.find_prompt(buffer.to_bytes(), patterns[:])
        }
        check(found)
      },
    },
  ]
}

///|
fn regex_workload() -> Workload raise {
  let regex = @prompt.Pattern::regex("answer:([0-9]+)>")
  let patterns = [regex]
  let chunks = Array::make(32, Bytes::make(256, b'x'))
  chunks.push(b"ans")
  chunks.push(b"wer:42>")
  let total = 32 * 256 + b"answer:42>".length()
  {
    name: "regex_rescan_capture",
    input_bytes: total,
    chunk_bytes: 256,
    verify: fn() raise {
      let buffer = Buffer(capacity=total)
      let mut found = None
      for chunk in chunks {
        buffer.write_bytesview(chunk[:])
        found = @prompt.find_prompt(buffer.to_bytes(), patterns[:])
      }
      guard found is Some(hit) else {
        fail("regex benchmark input did not match")
      }
      assert_eq(hit.groups[0], Some(b"42"))
      assert_eq(hit.end, total)
    },
  }
}

///|
fn sgr_workload() -> Workload {
  let colored = b"\x1b[32mReady\x1b[0m"
  let data = Buffer()
  for _ in 0..<1024 {
    data.write_bytesview(colored[:])
  }
  let raw = data.to_bytes()
  {
    name: "sgr_stream",
    input_bytes: raw.length(),
    chunk_bytes: 256,
    verify: fn() raise {
      let filter = @prompt.SgrFilter::new()
      let mut length = 0
      for offset = 0; offset < raw.length(); offset = offset + 256 {
        let end = if offset + 256 < raw.length() {
          offset + 256
        } else {
          raw.length()
        }
        length += filter.feed(raw[offset:end]).length()
      }
      length += filter.finish().length()
      assert_eq(length, 5120)
      assert_eq(filter.raw_span(0, 5), Some((5, 10)))
    },
  }
}

///|
fn run_benchmark() -> Unit raise {
  let args = @env.args()
  let name = args[args.length() - 1]
  let workloads = exact_workloads()
  workloads.push(regex_workload())
  workloads.push(sgr_workload())
  for workload in workloads {
    if workload.name == name {
      let iterations = 8
      for _ in 0..<iterations {
        (workload.verify)()
      }
      let record : Json = {
        "name": workload.name,
        "iterations": iterations,
        "input_bytes": workload.input_bytes,
        "max_chunk_bytes": workload.chunk_bytes,
      }
      println(record.stringify())
      return
    }
  }
  fail("unknown benchmark workload")
}

///|
fn main {
  run_benchmark() catch {
    reason => {
      println("Benchmark failed: \{reason}")
      @env.exit(1)
    }
  }
}
