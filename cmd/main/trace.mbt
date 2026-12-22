///|
struct TraceStep {
  step : Int32
  operation : String
  mut status : String
  mut selected_choice : Int32?
}

///|
fn TraceStep::begin(
  trace : Array[TraceStep]?,
  index : Int32,
  step : Step,
) -> TraceStep? {
  trace.map(events => {
    let operation = match step {
      Wait(_) => "wait"
      Send(_) | SendCapture(_) | SendEnvironment(_) | SendKey(_) => "send"
      Resize(_) => "resize"
      Exit(_, _) => "exit"
    }
    let event = {
      step: index,
      operation,
      status: "interrupted",
      selected_choice: None,
    }
    events.push(event)
    event
  })
}

///|
fn with_trace(report : Json, trace : Array[TraceStep]?) -> Json {
  if trace is Some(events) && report is Object(fields) {
    fields["trace"] = Json::array(
      events.map(event => {
        let item : Json = {
          "step": event.step,
          "operation": event.operation,
          "status": event.status,
        }
        if event.selected_choice is Some(index) && item is Object(entries) {
          entries["selected_choice"] = Json::number(index.to_double())
        }
        item
      }),
    )
  }
  report
}
