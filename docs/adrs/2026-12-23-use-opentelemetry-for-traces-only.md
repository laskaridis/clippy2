# Use OpenTelemetry in the Rails app for traces only

## Status

**Status:** Accepted

## Context

The Rails app must produce metrics, logs and traces for the
[Grafana stack](2026-12-23-use-grafana-stack-for-observability.md). In OpenTelemetry for Ruby, traces are stable, but
[metrics and logs are still in development](https://opentelemetry.io/docs/languages/ruby/). The
[Twelve-Factor App ADR](2026-11-06-twelve-factor-app.md) applies to logs, so the app must write them to `stdout` and
must not write or manage log files. The app must also run without the observability services.

## Decision

The Rails app uses the OpenTelemetry SDK for traces, Yabeda with a Prometheus endpoint for metrics, and Lograge JSON
lines on `stdout` for logs, which the development process runner copies to a file that the collector reads.

## Trade-off

We give up a single instrumentation API and a single export path for all signals, which is acceptable because each
signal then uses a mature library.

## Reasoning

OpenTelemetry metrics and logs for Ruby are still in development, and code instrumented against them could break as they
change.

## Consequences

- The app does not depend on OpenTelemetry APIs that are still in development.
- Metrics and logs never block on the collector, because it scrapes the first and reads the second. Only traces are
  pushed, and their export is off when no endpoint is set.
- The app follows factor XI in development and production. Tests still write `web/log/test.log`, the Rails default.
- Production can route the same `stdout` stream elsewhere, but its `log_tags` setting puts the request id before the
  JSON of each request line. A collector there must expect that, or the setting must go.
- Logs reach Loki only when the app is started through `bin/dev`, because its process runner does the copying.
- Developers maintain three libraries and three collection paths instead of one.
- Custom counters are written against Yabeda. Moving to OpenTelemetry metrics later means rewriting them.
- Metrics live in the memory of the process that records them, and only the one Puma process serves them. Several Puma
  workers would give incomplete request metrics, and Solid Queue running jobs in its own processes, as in production,
  would lose the account email counters. Production needs a solution for both.
- Logs are linked to traces only if Lograge adds the trace id to each line.
- `stdout` mixes request lines with all other `Rails.logger` messages, including SQL values and email bodies. The
  collector must keep only the request lines, and a mistake in that filter would send sensitive values to Loki.
- Job logs and other `Rails.logger` messages do not reach Loki. They stay in the terminal and the local file.
- Log lines written while the container is down are skipped.

## Alternative Options

- Use the OpenTelemetry SDK for all three signals.
  **Pros:** One API and one export path for metrics, logs and traces.
  **Cons:** The Ruby implementations of metrics and logs are still in development.
  **Rejected:** Two of the three signals would rest on APIs that are not stable.

- Let the app write request logs to a dedicated file.
  **Pros:** The file holds only request lines, so no sensitive message can reach Loki.
  **Cons:** The app writes and manages a log file.
  **Rejected:** It breaks factor XI, which the Twelve-Factor App ADR adopts.
