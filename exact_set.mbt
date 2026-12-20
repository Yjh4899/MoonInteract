///|
/// Incrementally matches exact prompts with the same ordering as find_prompt.
pub struct ExactPromptSet {
  candidates : Array[(Bytes, PromptBuffer?)]
  mut remaining : Int32
}

///|
pub fn ExactPromptSet::new(
  needles : ArrayView[Bytes],
  limit~ : Int32,
) -> ExactPromptSet raise {
  if needles.length() == 0 || needles.length() > 32 || limit <= 0 {
    raise InvalidPatterns
  }
  let candidates = []
  for needle in needles {
    if needle.length() == 0 {
      raise InvalidPatterns
    }
    let matcher = if needle.length() <= limit {
      Some(PromptBuffer::new(needle, limit~))
    } else {
      None
    }
    candidates.push((needle, matcher))
  }
  { candidates, remaining: limit, }
}

///|
/// Feed a read in full before selecting the earliest completed start.
/// Start a new set after a successful match.
pub fn ExactPromptSet::feed(
  self : ExactPromptSet,
  chunk : Bytes,
) -> PromptMatch? raise {
  if chunk.length() > self.remaining {
    raise BufferLimit
  }
  self.remaining -= chunk.length()
  let mut best : PromptMatch? = None
  for index, entry in self.candidates {
    let (needle, matcher) = entry
    if matcher is Some(active) && active.feed(chunk) is Some(end) {
      let start = end - needle.length()
      if best is None || (best is Some(current) && start < current.start) {
        best = Some({ index, start, end, content: needle, groups: [], })
      }
    }
  }
  best
}
