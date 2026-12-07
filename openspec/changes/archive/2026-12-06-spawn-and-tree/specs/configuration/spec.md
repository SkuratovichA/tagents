## ADDED Requirements

### Requirement: The projects section
The file MAY carry `[projects]` with `worker_model`, the model alias a worker is started on when `--model` is not given, `sonnet` when absent. The shipped example SHALL name it.

#### Scenario: Read from a file
- **WHEN** the file has `[projects]` with `worker_model = "haiku"`
- **THEN** `tagents --config` prints the leaf `projects.worker_model` with the value `haiku` and `tagents --check` has nothing to say
