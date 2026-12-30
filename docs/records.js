const recordings = {
  "setup": {
    "scenario": {
      "$schema": "../schema/scenario.schema.json",
      "program": "/bin/sh",
      "args": [
        "-c",
        "printf 'Name? '; IFS= read -r name; printf 'Template (cli/web)? '; IFS= read -r template; printf 'Created %s using %s\\n' \"$name\" \"$template\"; test \"$name:$template\" = demo:cli"
      ],
      "step_timeout_ms": 2000,
      "steps": [
        {
          "op": "expect",
          "text": "Name? "
        },
        {
          "op": "send",
          "text": "demo"
        },
        {
          "op": "expect_any",
          "choices": [
            {
              "text": "Template (gui)? ",
              "reply": "gui"
            },
            {
              "text": "Template (cli/web)? ",
              "reply": "cli"
            }
          ]
        },
        {
          "op": "expect",
          "regex": "Created (demo) using (cli)"
        },
        {
          "op": "exit",
          "code": 0
        }
      ]
    },
    "report": {
      "ok": true,
      "steps": 5,
      "trace": [
        {
          "step": 1,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 2,
          "operation": "send",
          "status": "passed"
        },
        {
          "step": 3,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 2
        },
        {
          "step": 4,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 5,
          "operation": "exit",
          "status": "passed"
        }
      ]
    },
    "output": "Name? demo\nTemplate (cli/web)? cli\nCreated demo using cli\n"
  },
  "sqlite": {
    "scenario": {
      "program": "sqlite3",
      "args": [
        ":memory:"
      ],
      "step_timeout_ms": 3000,
      "steps": [
        {
          "op": "expect",
          "text": "sqlite> ",
          "reply": "CREATE TABLE items(value TEXT);"
        },
        {
          "op": "expect",
          "text": "sqlite> ",
          "reply": "INSERT INTO items VALUES ('moonbit-result');"
        },
        {
          "op": "expect",
          "text": "sqlite> ",
          "reply": "SELECT value FROM items;"
        },
        {
          "op": "expect",
          "regex": "[\\r\\n]moonbit-result[\\r\\n]"
        },
        {
          "op": "expect",
          "text": "sqlite> ",
          "reply": ".quit"
        },
        {
          "op": "exit",
          "code": 0
        }
      ]
    },
    "report": {
      "ok": true,
      "steps": 6,
      "trace": [
        {
          "step": 1,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 2,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 3,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 4,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 5,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 6,
          "operation": "exit",
          "status": "passed"
        }
      ]
    },
    "output": "SQLite version 3.40.1 2022-12-28 14:03:47\nEnter \".help\" for usage hints.\nsqlite> CREATE TABLE items(value TEXT);\nsqlite> INSERT INTO items VALUES ('moonbit-result');\nsqlite> SELECT value FROM items;\nmoonbit-result\nsqlite> .quit\n"
  },
  "retry": {
    "scenario": {
      "program": "/bin/sh",
      "args": [
        "-c",
        "printf 'Choice? '; IFS= read -r choice; if [ \"$choice\" != 1 ]; then printf 'Invalid choice\\nChoice? '; IFS= read -r choice; fi; test \"$choice\" = 1 && printf 'Accepted\\n'"
      ],
      "steps": [
        {
          "op": "expect",
          "text": "Choice? ",
          "reply": "bad"
        },
        {
          "op": "expect",
          "text": "Invalid choice"
        },
        {
          "op": "expect",
          "text": "Choice? ",
          "reply": "1"
        },
        {
          "op": "expect",
          "text": "Accepted"
        },
        {
          "op": "exit",
          "code": 0
        }
      ]
    },
    "report": {
      "ok": true,
      "steps": 5,
      "trace": [
        {
          "step": 1,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 2,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 3,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 4,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 5,
          "operation": "exit",
          "status": "passed"
        }
      ]
    },
    "output": "Choice? bad\nInvalid choice\nChoice? 1\nAccepted\n"
  },
  "timeout": {
    "scenario": {
      "program": "/bin/sh",
      "args": [
        "-c",
        "printf 'Ready'; IFS= read -r line"
      ],
      "step_timeout_ms": 100,
      "steps": [
        {
          "op": "expect",
          "text": "Ready"
        },
        {
          "op": "expect",
          "text": "Never printed"
        },
        {
          "op": "exit",
          "code": 0
        }
      ]
    },
    "report": {
      "ok": false,
      "step": 2,
      "kind": "timeout",
      "expected": [
        "Never printed"
      ],
      "detail": "Prompt wait exceeded 100 ms",
      "output_tail": "",
      "trace": [
        {
          "step": 1,
          "operation": "wait",
          "status": "passed",
          "selected_choice": 1
        },
        {
          "step": 2,
          "operation": "wait",
          "status": "failed"
        }
      ]
    },
    "output": "Ready"
  }
};
