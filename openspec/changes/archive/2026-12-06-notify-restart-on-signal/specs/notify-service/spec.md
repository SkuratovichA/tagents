## MODIFIED Requirements

### Requirement: Stopping the service
`run` SHALL stop on SIGTERM, SIGINT or SIGHUP (a closed terminal). It SHALL stop taking events at once, let a post in flight finish, drop what was queued behind it, release the lock last and switch the events stream off, as the `event-stream` capability describes; only then does it exit.

#### Scenario: stop on SIGTERM
- **WHEN** the service receives SIGTERM
- **THEN** it exits 143 with neither the lock nor the events stream left on

#### Scenario: stop during a post
- **WHEN** a stop arrives while a notice is being posted
- **THEN** the stop completes after that post settles and no later queued event posts

#### Scenario: a stream that will not close
- **WHEN** closing the stream fails
- **THEN** the failure is logged, the lock is still released and the service still finishes

### Requirement: Exit codes of run
`run` SHALL exit 0 when it deliberately does not run (another service holds the lock, backend `none`, an unsupported OS). It SHALL exit 143 when a signal stops it, so that launchd restarts a stop nobody asked for, and 1 when it fails to start; launchd retries both at most every 5 minutes.

#### Scenario: backend none
- **WHEN** the backend is `none`
- **THEN** the service logs `backend none: nothing to post; exiting`, releases the lock and exits 0

#### Scenario: start fails
- **WHEN** the service throws while starting
- **THEN** `run` exits 1 and the lock is released

#### Scenario: a signal during a failing start
- **WHEN** a signal arrives while a start is failing
- **THEN** `run` releases the lock, writes no `stopping` line and exits 143
